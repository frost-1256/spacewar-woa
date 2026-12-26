# SPDX-License-Identifier: MIT
# Apply the verified Nothing Phone (1) (spacewar / SM7325) WoA + Akatsuki baseline settings
# offline (Gadget mode R:\ + Y:\) or online (local / WinRM), solving all known reinstall traps:
#   1. BCD: testsigning=Yes, nointegritychecks=Yes, debug=No, removes legacy numproc cap
#   2. Boot-disabled subsystems: ConfigFlags=1 on ADSP, AMSS, QSM, CDSP, legacy QCOM0A36
#   3. Services: qci2c Start=4, cnghwassist Start=4, QcTrEE Start=3
#   4. QcTrEE\Parameters: FSListener=0, QseeLogBuffer=0, exact 3 working SecureServices
#   5. Wi-Fi PILC (QCOM06E0) & WPSS (QCOM0AE2) & SSDD (QCOM0A20) hardware keys from backup dir
#   6. WCN6750 Net class fwVersion=00816 & GlobalDebugLogOutput=0
#   7. Power: SleepStudyDisabled=1 (prevents BugCheck 0xA0/0x605)
#   8. Optional SAM PwdLastSet fix (prevents WinRM / AutoAdminLogon 0xC0000071)
#   9. Optional public test cert import + Akatsuki Epinephrine forced bind (online)
#
# Usage (offline from PC in Administrator PowerShell, phone in Gadget mode R:\ and Y:\):
#   powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 -OfflineWinRoot R:\ -OfflineEspRoot Y:\ -BackupDir "C:\backups\spacewar-20261225" [-FixPwdLastSet] [-DryRun]
# Usage (online on phone or via WinRM):
#   powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 -Local -BackupDir "C:\spacewar-backup" [-TestCertCer "C:\certs\spacewar_test.cer"] [-EpinephrineInf "C:\epinephrine\Epinephrine.inf"]

param(
    [string]$OfflineWinRoot,
    [string]$OfflineEspRoot,
    [switch]$Local,
    [string]$BackupDir,
    [string]$TestCertCer,
    [string]$EpinephrineInf,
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
    $qtPath = "$PsSysPrefix\Services\QcTrEE\Parameters"
    Set-RegDwordSafe $qtPath 'FSListener' 0
    Set-RegDwordSafe $qtPath 'QseeLogBuffer' 0
    $secKeep = @('{16A1AB50-7413-4875-893D-2E5AA0B79888}', '{AE865C08-4A07-404D-BE51-D9A0465E23E5}', '{EB3C7242-1B1A-4D51-AB55-F268F018F860}')
    $secDir = "$qtPath\SecureServices"
    if (Test-Path $secDir) {
        Get-ChildItem $secDir | ForEach-Object {
            $want = if ($_.PSChildName.ToUpperInvariant() -in $secKeep) { 1 } else { 0 }
            Set-RegDwordSafe $_.PSPath 'Enabled' $want
        }
    }

    # 4. Boot-disable known crash/unused subsystems (ConfigFlags = 1)
    $disableList = @(
        'Enum\ACPI\QCOM0A1B\2&daba3ff&0',
        'Enum\ACPI\QCOM0A1C\2&daba3ff&0',
        'Enum\ACPI\QCOM0A1E\2&daba3ff&0',
        'Enum\ACPI\QCOM0AB0\2&daba3ff&0',
        'Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0'
    )
    foreach ($rel in $disableList) {
        Set-ConfigFlagsDisableBit "$PsSysPrefix\$rel"
    }

    # 5. Services
    if (Test-Path "$PsSysPrefix\Services\qci2c")       { Set-RegDwordSafe "$PsSysPrefix\Services\qci2c" 'Start' 4 }
    if (Test-Path "$PsSysPrefix\Services\cnghwassist") { Set-RegDwordSafe "$PsSysPrefix\Services\cnghwassist" 'Start' 4 }
    if (Test-Path "$PsSysPrefix\Services\QcTrEE")      { Set-RegDwordSafe "$PsSysPrefix\Services\QcTrEE" 'Start' 3 }

    # 6. WLAN Net class fwVersion=00816 & GlobalDebugLogOutput=0
    $netClass = "$PsSysPrefix\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}"
    if (Test-Path $netClass) {
        Get-ChildItem $netClass -ErrorAction SilentlyContinue | ForEach-Object {
            $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
            if ($p -and ($p.DriverDesc -match 'Qualcomm|WCN6750|FastConnect' -or $p.fwVersion)) {
                Step-Log "WLAN $($_.PSChildName): fwVersion=00816, GlobalDebugLogOutput=0"
                if (-not $DryRun) {
                    Set-ItemProperty $_.PSPath -Name fwVersion -Value '00816' -Type String
                    Set-ItemProperty $_.PSPath -Name GlobalDebugLogOutput -Value 0 -Type DWord
                }
            }
        }
    }

    # 7. SleepStudyDisabled=1
    Set-RegDwordSafe "$PsSysPrefix\Control\Power" 'SleepStudyDisabled' 1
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
