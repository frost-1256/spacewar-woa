# SPDX-License-Identifier: MIT
# Apply the verified Nothing Phone (1) (spacewar / SM7325) WoA + Akatsuki baseline settings
# offline (Gadget mode R:\ + Y:\) or online (local / WinRM), solving all known reinstall traps:
#   1. BCD: testsigning=Yes, nointegritychecks=Yes, debug=No, removes legacy numproc cap
#   2. Boot-disabled subsystems: ConfigFlags=1 on AMSS, QSM, legacy QCOM0A36 (plus ADSP unless -EnableAdsp, CDSP unless -EnableCdsp)
#   3. Services & HAL guard: qci2c Start=4 (when present; absent with OSS spacewar-qup), cnghwassist Start=4, QcTrEE Start=3 (or 4 during 26H2 specialize via -DeferQcTrEE), removes HalExtQCWdogTimer OSExtensionDatabase entry
#   4. QcTrEE\Parameters: FSListener=0, QseeLogBuffer=0, RegisterShmBridge=1, exact 3 working SecureServices
#   5. Wi-Fi PILC (QCOM06E0) & WPSS (QCOM0AE2) & SSDD (QCOM0A20) hardware keys from backup dir
#   6. WCN6750 Net class: GlobalDebugLogOutput=0 (preserves existing 00228/00816 fwVersion unless -WlanFwVersion is specified)
#   7. Power, UFS & Tablet: SleepStudyDisabled=1, HibernateEnabled=0, HiberbootEnabled=0, PreventDeviceEncryption=1, DisableDeleteNotify=1, ConvertibleSlateMode=0, EpiSensorRpc AutoAttach=1
#   8. Optional: -EnableAdsp (DSDT v35+ + WaitForVolStartupAppComplete=0), -EnableCdsp, -EnableUsbOtg (URS Host), -DisableVirtualButtonKeyboard (COL01 touch-keyboard fix)
#   9. Optional SAM PwdLastSet fix (prevents WinRM / AutoAdminLogon 0xC0000071)
#  10. Optional public test cert import + Akatsuki Epinephrine first-time forced bind (online)
#
# Usage (offline from PC in Administrator PowerShell, phone in Gadget mode R:\ and Y:\):
#   powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 -OfflineWinRoot R:\ -OfflineEspRoot Y:\ -BackupDir "C:\backups\spacewar-latest" [-EnableAdsp] [-EnableUsbOtg] [-DisableVirtualButtonKeyboard] [-FixPwdLastSet] [-DryRun]
# Usage (online on phone or via WinRM):
#   powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 -Local -BackupDir "C:\spacewar-backup" [-EnableAdsp] [-EnableUsbOtg] [-DisableVirtualButtonKeyboard] [-TestCertCer "C:\certs\spacewar_test.cer"] [-EpinephrineInf "C:\epinephrine\Epinephrine.inf"]

param(
    [string]$OfflineWinRoot,
    [string]$OfflineEspRoot,
    [switch]$Local,
    [string]$BackupDir,
    [string]$TestCertCer,
    [string]$EpinephrineInf,
    [switch]$ForceLiveEpinephrineUpdate,
    [switch]$EnableAdsp,
    [switch]$EnableCdsp,
    [switch]$DeferQcTrEE,
    [string]$WlanFwVersion,
    [switch]$EnableUsbOtg,
    [switch]$DisableVirtualButtonKeyboard,
    [switch]$FixPwdLastSet,
    [switch]$KeepNumProc4,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

if (-not $OfflineWinRoot -and -not $Local) {
    throw 'Specify -OfflineWinRoot <drive> (with -OfflineEspRoot <drive>) or -Local'
}

function Step-Log([string]$Msg) {
    if ($DryRun) { Write-Host "[DRY-RUN] $Msg" } else { Write-Host "[APPLY]   $Msg" }
}

function Import-RemappedReg {
    param([string]$RegFile, [string]$TargetPrefix)
    if (-not (Test-Path $RegFile)) {
        Write-Warning "Backup .reg not found (skipped): $RegFile"
        return
    }
    Step-Log "Importing $(Split-Path -Leaf $RegFile) -> $TargetPrefix"
    if ($DryRun) { return }
    if ($TargetPrefix -eq 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet') {
        & reg.exe import $RegFile | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "reg import failed: $RegFile" }
        return
    }
    $txt = Get-Content -Path $RegFile -Raw -Encoding Unicode
    $txt = $txt -replace 'HKEY_LOCAL_MACHINE\\SYSTEM\\CurrentControlSet', $TargetPrefix
    $tmp = Join-Path $env:TEMP ("sw_remap_" + [guid]::NewGuid().ToString('N') + '.reg')
    try {
        Set-Content -Path $tmp -Value $txt -Encoding Unicode -NoNewline
        & reg.exe import $tmp | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "reg import failed (remapped): $RegFile" }
    } finally {
        Remove-Item -Force $tmp -ErrorAction SilentlyContinue
    }
}

function Set-RegDwordSafe {
    param([string]$Path, [string]$Name, [int]$Value)
    Step-Log "Set $Path\$Name = $Value"
    if ($DryRun) { return }
    if (-not (Test-Path $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }
    Set-ItemProperty -Path $Path -Name $Name -Value $Value -Type DWord
}

function Set-ConfigFlagsDisableBit {
    param([string]$Path)
    Step-Log "Set $Path\ConfigFlags |= 1"
    if ($DryRun) { return }
    if (-not (Test-Path $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }
    $cur = (Get-ItemProperty -Path $Path -Name ConfigFlags -ErrorAction SilentlyContinue).ConfigFlags
    $next = if ($null -ne $cur) { ([int]$cur) -bor 1 } else { 1 }
    Set-ItemProperty -Path $Path -Name ConfigFlags -Value $next -Type DWord
}

function Clear-ConfigFlagsDisableBit {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return }
    Step-Log "Clear $Path\ConfigFlags bit 0 (enable)"
    if ($DryRun) { return }
    $cur = (Get-ItemProperty -Path $Path -Name ConfigFlags -ErrorAction SilentlyContinue).ConfigFlags
    $next = if ($null -ne $cur) { ([int]$cur) -band (-bnot 1) } else { 0 }
    Set-ItemProperty -Path $Path -Name ConfigFlags -Value $next -Type DWord
}

function Apply-SystemHiveBaseline {
    param([string]$PsSysPrefix, [string]$RegSysPrefix, [string]$BcdStorePath, [bool]$IsOffline)

    # 1. BCD (never touch host BCD when running offline without -OfflineEspRoot!)
    if ($IsOffline -and -not $BcdStorePath) {
        Write-Warning 'Offline mode without -OfflineEspRoot: skipping BCD edits (will NOT touch host PC BCD).'
    } else {
        $bcdBase = if ($BcdStorePath) { @('/store', $BcdStorePath) } else { @() }
        $bcdTarget = if ($BcdStorePath) { '{default}' } else { '{current}' }
        Step-Log "BCD ($bcdTarget): testsigning=on, nointegritychecks=on, debug=off"
        if (-not $DryRun) {
            & bcdedit.exe @bcdBase /set $bcdTarget testsigning on | Out-Null
            & bcdedit.exe @bcdBase /set $bcdTarget nointegritychecks on | Out-Null
            & bcdedit.exe @bcdBase /set $bcdTarget debug off | Out-Null
            if ($KeepNumProc4) {
                & bcdedit.exe @bcdBase /set $bcdTarget numproc 4 | Out-Null
            } else {
                # IRM-fixed UEFI (Mu-Silicium main) cures BugCheck 0x101 on all 8 cores.
                $null = & bcdedit.exe @bcdBase /deletevalue $bcdTarget numproc 2>&1
            }
        }
    }

    # 2. Import saved PILC / WPSS / SSDD / QcTrEE keys first (if BackupDir provided)
    if ($BackupDir) {
        foreach ($f in @('qctree_params.reg', 'pilc_qcom06e0.reg', 'wpss_qcom0ae2.reg', 'ssdd_qcom0a20.reg')) {
            Import-RemappedReg (Join-Path $BackupDir $f) $RegSysPrefix
        }
    }

    # 3. Enforce QcTrEE safe baseline even without a backup file
    #    (On Windows 11 26H2 first-boot specialize, QcTrEE.inf overwrites these keys back to FSListener=1 /
    #    QseeLogBuffer=1 / 5 extra SecureServices; pass -DeferQcTrEE offline before first boot, then re-run post-OOBE.)
    $qtPath = "$PsSysPrefix\Services\QcTrEE\Parameters"
    Set-RegDwordSafe $qtPath 'FSListener' 0
    Set-RegDwordSafe $qtPath 'QseeLogBuffer' 0
    Set-RegDwordSafe $qtPath 'RegisterShmBridge' 1
    $secKeep = @('{16A1AB50-7413-4875-893D-2E5AA0B79888}', '{AE865C08-4A07-404D-BE51-D9A0465E23E5}', '{EB3C7242-1B1A-4D51-AB55-F268F018F860}')
    $secDir = "$qtPath\SecureServices"
    if (Test-Path $secDir) {
        Get-ChildItem $secDir | ForEach-Object {
            $want = if ($_.PSChildName.ToUpperInvariant() -in $secKeep) { 1 } else { 0 }
            Set-RegDwordSafe $_.PSPath 'Enabled' $want
        }
    }

    # 3b. Guard against HalExtQCWdogTimer7325 (CSRT VEN_QCOM&DEV_100B -> APSS_WDOG_CTL SEA BugCheck 0x124/0x11)
    $wdogExt = "$PsSysPrefix\Control\OSExtensionDatabase\VEN_QCOM&DEV_100B"
    if (Test-Path $wdogExt) {
        Step-Log "Removing unsafe HalExtQCWdogTimer OSExtensionDatabase entry: $wdogExt"
        if (-not $DryRun) {
            Remove-Item -Path $wdogExt -Recurse -Force
        }
    }

    # 4. Boot-disable known crash/unused subsystems (ConfigFlags = 1)
    $disableList = @(
        'Enum\ACPI\QCOM0A1C\2&daba3ff&0',
        'Enum\ACPI\QCOM0A1E\2&daba3ff&0',
        'Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0'
    )
    if ($EnableAdsp) {
        $adspBase = "$PsSysPrefix\Enum\ACPI\QCOM0A1B"
        if (Test-Path $adspBase) {
            Get-ChildItem $adspBase -ErrorAction SilentlyContinue | ForEach-Object {
                Clear-ConfigFlagsDisableBit $_.PSPath
                Set-RegDwordSafe "$($_.PSPath)\Device Parameters" 'WaitForVolStartupAppComplete' 0
            }
        }
    } else {
        $disableList = @('Enum\ACPI\QCOM0A1B\2&daba3ff&0') + $disableList
    }
    if ($EnableCdsp) {
        $cdspBase = "$PsSysPrefix\Enum\ACPI\QCOM0AB0"
        if (Test-Path $cdspBase) {
            Get-ChildItem $cdspBase -ErrorAction SilentlyContinue | ForEach-Object {
                Clear-ConfigFlagsDisableBit $_.PSPath
            }
        }
    } else {
        $disableList += 'Enum\ACPI\QCOM0AB0\2&daba3ff&0'
    }
    foreach ($rel in $disableList) {
        Set-ConfigFlagsDisableBit "$PsSysPrefix\$rel"
    }

    # 5. Services
    if (Test-Path "$PsSysPrefix\Services\qci2c")       { Set-RegDwordSafe "$PsSysPrefix\Services\qci2c" 'Start' 4 }
    if (Test-Path "$PsSysPrefix\Services\cnghwassist") { Set-RegDwordSafe "$PsSysPrefix\Services\cnghwassist" 'Start' 4 }
    if (Test-Path "$PsSysPrefix\Services\QcTrEE") {
        $qtStart = if ($DeferQcTrEE) { 4 } else { 3 }
        Set-RegDwordSafe "$PsSysPrefix\Services\QcTrEE" 'Start' $qtStart
    }
    if (Test-Path "$PsSysPrefix\Services\EpiSensorRpc") {
        Set-RegDwordSafe "$PsSysPrefix\Services\EpiSensorRpc\Parameters" 'AutoAttach' 1
    }

    # 6. WLAN Net class GlobalDebugLogOutput=0 (preserve working 00228/00816 fwVersion unless -WlanFwVersion specified)
    $netClass = "$PsSysPrefix\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}"
    if (Test-Path $netClass) {
        Get-ChildItem $netClass -ErrorAction SilentlyContinue | ForEach-Object {
            $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
            if ($p -and ($p.DriverDesc -match 'Qualcomm|WCN6750|FastConnect' -or $p.fwVersion)) {
                $targetFw = if ($WlanFwVersion) { $WlanFwVersion } elseif ($p.fwVersion -in @('00228', '00816')) { $p.fwVersion } else { '00228' }
                Step-Log "WLAN $($_.PSChildName): fwVersion=$targetFw, GlobalDebugLogOutput=0"
                if (-not $DryRun) {
                    Set-ItemProperty $_.PSPath -Name fwVersion -Value $targetFw -Type String
                    Set-ItemProperty $_.PSPath -Name GlobalDebugLogOutput -Value 0 -Type DWord
                }
            }
        }
    }

    # 7. Power, BitLocker, UFS UNMAP & Tablet mode: SleepStudyDisabled=1, HibernateEnabled=0, HiberbootEnabled=0,
    #    PreventDeviceEncryption=1, DisableDeleteNotify=1 (stops OS SCSI UNMAP/TRIM), ConvertibleSlateMode=0
    Set-RegDwordSafe "$PsSysPrefix\Control\Power" 'SleepStudyDisabled' 1
    Set-RegDwordSafe "$PsSysPrefix\Control\Power" 'HibernateEnabled' 0
    Set-RegDwordSafe "$PsSysPrefix\Control\Session Manager\Power" 'HiberbootEnabled' 0
    Set-RegDwordSafe "$PsSysPrefix\Control\BitLocker" 'PreventDeviceEncryption' 1
    Set-RegDwordSafe "$PsSysPrefix\Control\FileSystem" 'DisableDeleteNotify' 1
    Set-RegDwordSafe "$PsSysPrefix\Control\FileSystem" 'NtfsDisableDeleteNotify' 1
    Set-RegDwordSafe "$PsSysPrefix\Control\FileSystem" 'RefsDisableDeleteNotify' 1
    Set-RegDwordSafe "$PsSysPrefix\Control\PriorityControl" 'ConvertibleSlateMode' 0

    # 8. Optional USB-C OTG Host default role (requires qcusbcucsi + QcXhciFilter staged)
    if ($EnableUsbOtg) {
        Set-RegDwordSafe "$PsSysPrefix\Control\USB" 'OsDefaultRoleSwitchMode' 1
        Set-RegDwordSafe "$PsSysPrefix\Control\USB" 'RoleSwitchMode' 1
    }

    # 9. Optional: disable ButtonConverter COL01 virtual HID Keyboard only (keeps COL02 Volume & COL03 Power intact)
    if ($DisableVirtualButtonKeyboard) {
        $col01Base = "$PsSysPrefix\Enum\HID\CONVERTEDDEVICE&COL01"
        if (Test-Path $col01Base) {
            Get-ChildItem $col01Base -ErrorAction SilentlyContinue | ForEach-Object {
                Set-ConfigFlagsDisableBit $_.PSPath
            }
        } else {
            Write-Warning 'HID\CONVERTEDDEVICE&COL01 not enumerated yet (run again after first boot).'
        }
    }
}

if ($OfflineWinRoot) {
    $winRoot = $OfflineWinRoot.TrimEnd('\')
    $sysHive = Join-Path $winRoot 'Windows\System32\config\SYSTEM'
    $samHive = Join-Path $winRoot 'Windows\System32\config\SAM'
    if (-not (Test-Path $sysHive)) { throw "SYSTEM hive not found: $sysHive" }
    $bcdStore = if ($OfflineEspRoot) { Join-Path ($OfflineEspRoot.TrimEnd('\')) 'EFI\Microsoft\Boot\BCD' } else { '' }
    if (-not $DryRun) {
        $bak = "$sysHive.pre-spacewar-apply-$(Get-Date -Format yyyyMMdd-HHmmss)"
        Copy-Item -Path $sysHive -Destination $bak -Force
        Write-Host "Backed up SYSTEM hive to $bak"
    }

    & reg.exe load HKLM\SW_APP_SYS $sysHive | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Failed to load offline SYSTEM hive (run as Administrator)' }
    try {
        $sel = Get-ItemProperty 'HKLM:\SW_APP_SYS\Select'
        $csName = 'ControlSet{0:D3}' -f [int]$sel.Default
        Apply-SystemHiveBaseline "HKLM:\SW_APP_SYS\$csName" "HKEY_LOCAL_MACHINE\SW_APP_SYS\$csName" $bcdStore $true
    } finally {
        [gc]::Collect()
        Start-Sleep -Milliseconds 300
        & reg.exe unload HKLM\SW_APP_SYS | Out-Null
    }

    if ($FixPwdLastSet -and (Test-Path $samHive)) {
        & reg.exe load HKLM\SW_APP_SAM $samHive | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Failed to load offline SAM hive' }
        try {
            $usersPath = 'HKLM:\SW_APP_SAM\Domains\Account\Users'
            if (-not (Test-Path $usersPath)) { $usersPath = 'HKLM:\SW_APP_SAM\SAM\Domains\Account\Users' }
            $nowFt = [DateTime]::UtcNow.ToFileTimeUtc()
            $ftBytes = [BitConverter]::GetBytes([int64]$nowFt)
            Get-ChildItem $usersPath -ErrorAction SilentlyContinue | ForEach-Object {
                if ($_.PSChildName -match '^[0-9A-Fa-f]{8}$') {
                    $rid = [Convert]::ToInt32($_.PSChildName, 16)
                    if ($rid -ge 1000) {
                        $f = (Get-ItemProperty $_.PSPath -Name F -ErrorAction SilentlyContinue).F
                        if ($f -and $f.Length -ge 0x20 -and [BitConverter]::ToInt64($f, 0x18) -eq 0) {
                            Step-Log "SAM RID $($_.PSChildName): setting PwdLastSet to current UTC FILETIME"
                            if (-not $DryRun) {
                                [Array]::Copy($ftBytes, 0, $f, 0x18, 8)
                                Set-ItemProperty $_.PSPath -Name F -Value $f -Type Binary
                            }
                        }
                    }
                }
            }
        } finally {
            [gc]::Collect()
            Start-Sleep -Milliseconds 300
            & reg.exe unload HKLM\SW_APP_SAM | Out-Null
        }
    }

    Write-Host 'Offline apply complete. Run spacewar-doctor.ps1 before safely ejecting Gadget volumes.'
    exit 0
}

# Online (-Local) mode
Apply-SystemHiveBaseline 'HKLM:\SYSTEM\CurrentControlSet' 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet' '' $false

# Disable S4 Hibernate, Fast Startup, OS TRIM/UNMAP, and ScheduledDefrag Retrim; set critical battery = Shutdown
Step-Log 'Power & UFS: powercfg /h off, Critical Battery = Shutdown, DisableDeleteNotify=1, disable ScheduledDefrag'
if (-not $DryRun) {
    $null = & powercfg.exe /h off 2>&1
    $null = & powercfg.exe /setdcvalueindex SCHEME_CURRENT SUB_BATTERY BATACTIONCRIT 3 2>&1
    $null = & powercfg.exe /setacvalueindex SCHEME_CURRENT SUB_BATTERY BATACTIONCRIT 3 2>&1
    $null = & powercfg.exe /setactive SCHEME_CURRENT 2>&1
    $null = & fsutil.exe behavior set DisableDeleteNotify NTFS 1 2>&1
    $null = & fsutil.exe behavior set DisableDeleteNotify ReFS 1 2>&1
    Disable-ScheduledTask -TaskPath '\Microsoft\Windows\Defrag\' -TaskName 'ScheduledDefrag' -ErrorAction SilentlyContinue | Out-Null
}

if ($DisableVirtualButtonKeyboard) {
    Set-RegDwordSafe 'HKCU:\Software\Microsoft\TabletTip\1.7' 'EnableDesktopModeAutoInvoke' 1
    Set-RegDwordSafe 'HKCU:\Software\Microsoft\TabletTip\1.7' 'DisableNewKeyboardExperience' 0
    Set-RegDwordSafe 'HKCU:\Software\Microsoft\TabletTip\1.7' 'TouchKeyboardTapInvoke' 2
}

if ($TestCertCer) {
    if (-not (Test-Path $TestCertCer)) { throw "Cert file not found: $TestCertCer" }
    Step-Log "Importing public test cert into LocalMachine\Root and TrustedPublisher: $TestCertCer"
    if (-not $DryRun) {
        Import-Certificate -FilePath $TestCertCer -CertStoreLocation 'Cert:\LocalMachine\Root' | Out-Null
        Import-Certificate -FilePath $TestCertCer -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' | Out-Null
    }
}

if ($EpinephrineInf) {
    $infFull = (Resolve-Path $EpinephrineInf).Path
    $curEpi = Get-PnpDevice -InstanceId 'ACPI\VEN_AKAT&DEV_0001&SUBSYS_IDP07325&REV_0118\0' -ErrorAction SilentlyContinue
    $curVer = if ($curEpi) { (Get-PnpDeviceProperty -InstanceId $curEpi.InstanceId -KeyName 'DEVPKEY_Device_DriverVersion' -ErrorAction SilentlyContinue).Data } else { '' }
    if ($curEpi -and $curEpi.Status -eq 'OK' -and $curVer -like '20.*' -and -not $ForceLiveEpinephrineUpdate) {
        throw "Epinephrine ($curVer) is already active under DWM; live hot-swap can trigger BugCheck 0x10E. Stage via pnputil/DriverStore and reboot, or pass -ForceLiveEpinephrineUpdate to override."
    }
    Step-Log "Binding Akatsuki Epinephrine to ACPI\AKAT0001 (INSTALLFLAG_FORCE): $infFull"
    if (-not $DryRun) {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class SpacewarNewDev {
  [DllImport("newdev.dll", CharSet = CharSet.Unicode, SetLastError = true)]
  public static extern bool UpdateDriverForPlugAndPlayDevicesW(
      IntPtr hwndParent, string HardwareId, string FullInfPath, uint InstallFlags, out bool bRebootRequired);
}
"@
        $reboot = $false
        $ok = [SpacewarNewDev]::UpdateDriverForPlugAndPlayDevicesW([IntPtr]::Zero, 'ACPI\AKAT0001', $infFull, 1, [ref]$reboot)
        if (-not $ok) { throw ("UpdateDriverForPlugAndPlayDevicesW failed: Win32 err=" + [Runtime.InteropServices.Marshal]::GetLastWin32Error()) }
        Write-Host "Epinephrine bound successfully (rebootRequired=$reboot)"
    }
}

Write-Host 'Online apply complete. Run spacewar-doctor.ps1 -Local to verify.'
