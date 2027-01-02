# SPDX-License-Identifier: MIT
# Read-only health & preflight verifier for Nothing Phone (1) (spacewar / SM7325) WoA + OSS drivers.
# Checks reinstall traps (BCD, HalExtQCWdogTimer, boot-disabled subsystems, ADSP/CDSP,
# qci2c/cnghwassist, QcTrEE, PILC/WPSS Wi-Fi chain, WCN6750 fwVersion 00228/00816,
# EpiUfsGuard, PreventDeviceEncryption, SleepStudyDisabled, HibernateEnabled,
# ConvertibleSlateMode, EpiSensorRpc AutoAttach, SAM PwdLastSet) plus live PnP checks
# (Epinephrine, Touch, Audio, Glyph, Sensors, Haptics, Flash LED, Cameras, Venus VPU,
# CDSP/NPU, GNSS, NFC, Cellular Modem, OSS QUPv3 spacewar-qup, Windows Hello
# Fingerprint spacewar-fingerprint, USB-C UCSI/URS, Battery, Bluetooth, Wi-Fi).
#
# Usage (online via WinRM):
#   powershell -ExecutionPolicy Bypass -File spacewar-doctor.ps1 -ComputerName <PHONE_IP> -CredentialXml "$env:USERPROFILE\phone_cred.xml"
# Usage (offline from PC with phone Windows mounted at R: and ESP at Y:):
#   powershell -ExecutionPolicy Bypass -File spacewar-doctor.ps1 -OfflineWinRoot R:\ -OfflineEspRoot Y:\
# Usage (locally on the phone):
#   powershell -ExecutionPolicy Bypass -File spacewar-doctor.ps1 -Local

param(
    [string]$ComputerName,
    [string]$CredentialXml,
    [switch]$Local,
    [string]$OfflineWinRoot,
    [string]$OfflineEspRoot
)

$ErrorActionPreference = 'Stop'

$checkCore = {
    param([string]$SysPrefix, [string]$BcdStorePath, [string]$SamPrefix, [bool]$IsOnline)

    $results = New-Object System.Collections.Generic.List[object]
    function Add-Check {
        param([string]$Name, [string]$Status, [string]$Detail)
        $results.Add([pscustomobject]@{ Status = $Status; Check = $Name; Detail = $Detail })
    }

    # 1. BCD checks (never read host PC BCD when running offline without -OfflineEspRoot!)
    if (-not $IsOnline -and -not $BcdStorePath) {
        Add-Check 'BCD' 'WARN' 'Offline mode without -OfflineEspRoot: BCD skipped (pass -OfflineEspRoot Y:\ to check phone BCD)'
    } else {
        $bcdArgs = if ($BcdStorePath) { @('/store', $BcdStorePath, '/enum', '{default}') } else { @('/enum', '{current}') }
        $bcdOut = (& bcdedit.exe @bcdArgs 2>&1) -join "`n"
        if ($LASTEXITCODE -ne 0) {
            Add-Check 'BCD' 'FAIL' "bcdedit failed: $bcdOut"
        } else {
            $ts = $bcdOut -match 'testsigning\s+Yes'
            $dbg = $bcdOut -match 'debug\s+Yes'
            $np = $bcdOut -match 'numproc\s+(\d+)'
            if ($ts) { Add-Check 'BCD testsigning' 'PASS' 'testsigning = Yes' }
            else { Add-Check 'BCD testsigning' 'FAIL' 'testsigning is NOT Yes (test-signed drivers will fail to load)' }

            if (-not $dbg) { Add-Check 'BCD debug' 'PASS' 'debug = No (no debugger wait stall)' }
            else { Add-Check 'BCD debug' 'WARN' 'debug = Yes (may stall boot if no KD host attached)' }

            if (-not $np) { Add-Check 'BCD numproc' 'PASS' 'all 8 cores active (requires IRM-fixed UEFI from Mu-Silicium main)' }
            else { Add-Check 'BCD numproc' 'WARN' "numproc=$($Matches[1]) set (only needed on old pre-IRM-fix UEFI)" }
        }
    }

    # 2. Boot-disabled subsystems (ConfigFlags bit 0 = 1)
    $mustDisable = @(
        @{ Id = 'ACPI\QCOM0A1C'; Name = 'AMSS (QCOM0A1C)' },
        @{ Id = 'ACPI\QCOM0A1E'; Name = 'QSM (QCOM0A1E)' },
        @{ Id = 'ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118'; Name = 'Legacy qcdxkm GPU0 (QCOM0A36)' }
    )
    foreach ($d in $mustDisable) {
        $base = "$SysPrefix\Enum\$($d.Id)"
        if (-not (Test-Path $base)) {
            Add-Check "Disable $($d.Name)" 'WARN' "Instance key absent yet ($($d.Id)); pre-create ConfigFlags=1 before first boot with driver pack"
            continue
        }
        $insts = Get-ChildItem $base -ErrorAction SilentlyContinue
        $bad = @()
        foreach ($i in $insts) {
            $cf = (Get-ItemProperty $i.PSPath -Name ConfigFlags -ErrorAction SilentlyContinue).ConfigFlags
            if (-not ($cf -band 1)) { $bad += "$($i.PSChildName)(ConfigFlags=$cf)" }
        }
        if ($bad.Count -eq 0 -and $insts.Count -gt 0) {
            Add-Check "Disable $($d.Name)" 'PASS' 'ConfigFlags=1'
        } else {
            Add-Check "Disable $($d.Name)" 'FAIL' ("Not disabled: " + ($bad -join ', '))
        }
    }

    # 2b. ADSP (QCOM0A1B): enabled on DSDT v35+ with spacewar_adsp.mbn (Battery/Audio/Sensors), disabled on DSDT <= v34b
    $adspBase = "$SysPrefix\Enum\ACPI\QCOM0A1B"
    if (-not (Test-Path $adspBase)) {
        Add-Check 'ADSP (QCOM0A1B)' 'WARN' 'Instance key absent yet'
    } else {
        $adspInst = Get-ChildItem $adspBase -ErrorAction SilentlyContinue | Select-Object -First 1
        $adspCf = if ($adspInst) { (Get-ItemProperty $adspInst.PSPath -Name ConfigFlags -ErrorAction SilentlyContinue).ConfigFlags } else { $null }
        if ($adspCf -band 1) {
            Add-Check 'ADSP (QCOM0A1B)' 'PASS' 'ConfigFlags=1 (boot-disabled; enable with DSDT v35+ & spacewar_adsp.mbn for Battery/Audio/Sensors)'
        } elseif ($IsOnline) {
            $adspPnp = Get-PnpDevice | Where-Object { $_.InstanceId -like 'ACPI\QCOM0A1B\*' } | Select-Object -First 1
            if ($adspPnp -and $adspPnp.Status -eq 'OK') {
                Add-Check 'ADSP (QCOM0A1B)' 'PASS' "ConfigFlags=0, Status=OK ($($adspPnp.FriendlyName))"
            } else {
                Add-Check 'ADSP (QCOM0A1B)' 'WARN' ("ConfigFlags=0, PnP Status=" + $(if ($adspPnp) { $adspPnp.Status } else { 'missing' }))
            }
        } else {
            Add-Check 'ADSP (QCOM0A1B)' 'WARN' 'ConfigFlags=0 (OK only on DSDT v35+ with spacewar_adsp.mbn; keep 1 on DSDT <= v34b)'
        }
    }

    # 2c. CDSP (QCOM0AB0): disabled unless stock spacewar_cdsp.mbn + EpiCdsp/EpiNpu are staged
    $cdspBase = "$SysPrefix\Enum\ACPI\QCOM0AB0"
    if (-not (Test-Path $cdspBase)) {
        Add-Check 'CDSP (QCOM0AB0)' 'WARN' 'Instance key absent yet'
    } else {
        $cdspInst = Get-ChildItem $cdspBase -ErrorAction SilentlyContinue | Select-Object -First 1
        $cdspCf = if ($cdspInst) { (Get-ItemProperty $cdspInst.PSPath -Name ConfigFlags -ErrorAction SilentlyContinue).ConfigFlags } else { $null }
        if ($cdspCf -band 1) {
            Add-Check 'CDSP (QCOM0AB0)' 'PASS' 'ConfigFlags=1 (boot-disabled; enable when spacewar_cdsp.mbn + EpiCdsp are staged)'
        } elseif ($IsOnline) {
            $cdspPnp = Get-PnpDevice | Where-Object { $_.InstanceId -like 'ACPI\QCOM0AB0\*' } | Select-Object -First 1
            if ($cdspPnp -and $cdspPnp.Status -eq 'OK') {
                Add-Check 'CDSP (QCOM0AB0)' 'PASS' "ConfigFlags=0, Status=OK ($($cdspPnp.FriendlyName))"
            } else {
                Add-Check 'CDSP (QCOM0AB0)' 'FAIL' ("ConfigFlags=0, PnP Status=" + $(if ($cdspPnp) { $cdspPnp.Status } else { 'missing' }))
            }
        } else {
            Add-Check 'CDSP (QCOM0AB0)' 'WARN' 'ConfigFlags=0 (OK only when spacewar_cdsp.mbn + CDSP Class Interfaces are staged)'
        }
    }

    # 2d. HalExtQCWdogTimer guard (CSRT VEN_QCOM&DEV_100B causes pre-display SEA BugCheck 0x124/0x11)
    $wdogExt = "$SysPrefix\Control\OSExtensionDatabase\VEN_QCOM&DEV_100B"
    if (Test-Path $wdogExt) {
        Add-Check 'HalExtQCWdogTimer guard' 'FAIL' 'OSExtensionDatabase\VEN_QCOM&DEV_100B present (causes BugCheck 0x124/0x11 SEA on APSS_WDOG_CTL)'
    } else {
        Add-Check 'HalExtQCWdogTimer guard' 'PASS' 'VEN_QCOM&DEV_100B absent'
    }

    # 3. Critical service Start values
    foreach ($svc in @(
        @{ Name = 'qci2c';       Want = 4; MissingOk = $true;  MissingDetail = 'absent / removed - normal with OSS QUPv3 spacewar-qup'; Why = 'Start!=4 risks WHEA 0x124' },
        @{ Name = 'cnghwassist'; Want = 4; MissingOk = $false; Why = 'Start!=4 causes boot issues' },
        @{ Name = 'QcTrEE';      Want = 3; MissingOk = $false; Why = 'Required for PIL/Wi-Fi chain' }
    )) {
        $sp = Get-ItemProperty "$SysPrefix\Services\$($svc.Name)" -Name Start -ErrorAction SilentlyContinue
        if (-not $sp) {
            if ($svc.MissingOk) {
                Add-Check "Service $($svc.Name)" 'PASS' $svc.MissingDetail
            } else {
                Add-Check "Service $($svc.Name)" 'WARN' "Service key missing ($($svc.Why))"
            }
        } elseif ($sp.Start -eq $svc.Want) {
            Add-Check "Service $($svc.Name)" 'PASS' "Start=$($sp.Start)"
        } else {
            Add-Check "Service $($svc.Name)" 'FAIL' "Start=$($sp.Start), expected $($svc.Want) ($($svc.Why))"
        }
    }

    # 4. QcTrEE\Parameters (prevents boot hang with SCM/Wi-Fi)
    $qtPath = "$SysPrefix\Services\QcTrEE\Parameters"
    $qt = Get-ItemProperty $qtPath -ErrorAction SilentlyContinue
    if (-not $qt) {
        Add-Check 'QcTrEE Parameters' 'FAIL' 'Services\QcTrEE\Parameters missing'
    } else {
        $fsl = $qt.FSListener
        $qlb = $qt.QseeLogBuffer
        $secDir = "$qtPath\SecureServices"
        $enabledSec = @()
        if (Test-Path $secDir) {
            Get-ChildItem $secDir | ForEach-Object {
                $en = (Get-ItemProperty $_.PSPath -Name Enabled -ErrorAction SilentlyContinue).Enabled
                if ($en -eq 1) { $enabledSec += $_.PSChildName.ToUpperInvariant() }
            }
        }
        $wantSec = @('{16A1AB50-7413-4875-893D-2E5AA0B79888}', '{AE865C08-4A07-404D-BE51-D9A0465E23E5}', '{EB3C7242-1B1A-4D51-AB55-F268F018F860}')
        $extra = @($enabledSec | Where-Object { $_ -notin $wantSec })
        $missing = @($wantSec | Where-Object { $_ -notin $enabledSec })
        if ($fsl -eq 0 -and $qlb -eq 0 -and $extra.Count -eq 0 -and $missing.Count -eq 0) {
            Add-Check 'QcTrEE Parameters' 'PASS' 'FSListener=0, QseeLogBuffer=0, exact 3 SecureServices enabled'
        } else {
            Add-Check 'QcTrEE Parameters' 'FAIL' ("FSListener=$fsl QseeLogBuffer=$qlb extra=[$($extra -join ',')] missing=[$($missing -join ',')]")
        }
    }

    # 5. Wi-Fi PILC (QCOM06E0) & WPSS (QCOM0AE2) hardware keys
    $pilcInst = Get-ChildItem "$SysPrefix\Enum\ACPI\QCOM06E0" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pilcInst) {
        $dp = "$($pilcInst.PSPath)\Device Parameters"
        $subs = @('IMEM', 'PGCM', 'PilConfig', 'SubsystemLoad\WPSS')
        $miss = @($subs | Where-Object { -not (Test-Path (Join-Path $dp $_)) })
        if ($miss.Count -eq 0) { Add-Check 'Wi-Fi PILC (QCOM06E0)' 'PASS' 'IMEM, PGCM, PilConfig, SubsystemLoad\WPSS present' }
        else { Add-Check 'Wi-Fi PILC (QCOM06E0)' 'FAIL' ("Missing Device Parameters subkeys: " + ($miss -join ', ')) }
    } else {
        Add-Check 'Wi-Fi PILC (QCOM06E0)' 'FAIL' 'ACPI\QCOM06E0 instance key missing (restore pilc_qcom06e0.reg)'
    }

    $wpssInst = Get-ChildItem "$SysPrefix\Enum\ACPI\QCOM0AE2" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($wpssInst) {
        $dp = "$($wpssInst.PSPath)\Device Parameters"
        $subs = @('Desktop\0', 'Mappings', 'PDInfo', 'Resources')
        $miss = @($subs | Where-Object { -not (Test-Path (Join-Path $dp $_)) })
        if ($miss.Count -eq 0) { Add-Check 'Wi-Fi WPSS (QCOM0AE2)' 'PASS' 'Desktop\0, Mappings, PDInfo, Resources present' }
        else { Add-Check 'Wi-Fi WPSS (QCOM0AE2)' 'FAIL' ("Missing Device Parameters subkeys: " + ($miss -join ', ')) }
    } else {
        Add-Check 'Wi-Fi WPSS (QCOM0AE2)' 'FAIL' 'ACPI\QCOM0AE2 instance key missing (restore wpss_qcom0ae2.reg)'
    }

    # 6. WLAN Net class fwVersion (00228 stock spacewar wpss.mbn OR 00816 Kodiak) & GlobalDebugLogOutput
    $netClass = "$SysPrefix\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}"
    $wlanSub = Get-ChildItem $netClass -ErrorAction SilentlyContinue | Where-Object {
        $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
        $p -and ($p.DriverDesc -match 'Qualcomm|WCN6750|FastConnect' -or $p.fwVersion)
    } | Select-Object -First 1
    if ($wlanSub) {
        $wp = Get-ItemProperty $wlanSub.PSPath
        if ($wp.fwVersion -in @('00228', '00816')) {
            $dbgNote = if ($wp.GlobalDebugLogOutput -eq 1) { ' (WARN: GlobalDebugLogOutput=1 slows WLAN)' } else { '' }
            Add-Check 'WLAN fwVersion' 'PASS' ("$($wlanSub.PSChildName): fwVersion=$($wp.fwVersion)$dbgNote")
        } else {
            Add-Check 'WLAN fwVersion' 'FAIL' ("$($wlanSub.PSChildName): fwVersion=$($wp.fwVersion), expected 00228 (spacewar wpss.mbn) or 00816")
        }
    } else {
        Add-Check 'WLAN fwVersion' 'WARN' 'WCN6750 Net class entry not created yet (use spacewar wpss.mbn + WlanFWVer=00228)'
    }

    # 7. Power, BitLocker, UFS 3-layer guard & Tablet mode settings
    $diskClass = "$SysPrefix\Control\Class\{4d36e967-e325-11ce-bfc1-08002be10318}"
    $diskLf = (Get-ItemProperty $diskClass -Name LowerFilters -ErrorAction SilentlyContinue).LowerFilters
    if ($diskLf -and ($diskLf -contains 'EpiUfsGuard')) {
        Add-Check 'UFS Guard (EpiUfsGuard)' 'PASS' ("DiskDrive LowerFilters=" + ($diskLf -join ','))
    } else {
        Add-Check 'UFS Guard (EpiUfsGuard)' 'WARN' 'EpiUfsGuard not in DiskDrive LowerFilters (recommended for LUN 1-5 & UNMAP protection)'
    }

    $bde = (Get-ItemProperty "$SysPrefix\Control\BitLocker" -Name PreventDeviceEncryption -ErrorAction SilentlyContinue).PreventDeviceEncryption
    if ($bde -eq 1) { Add-Check 'BitLocker PreventEnc' 'PASS' 'PreventDeviceEncryption=1' }
    else { Add-Check 'BitLocker PreventEnc' 'WARN' "PreventDeviceEncryption=$bde (1 recommended on 26H2 to prevent automatic BitLocker)" }

    if (Test-Path "$SysPrefix\Services\EpiSensorRpc") {
        $autoAtt = (Get-ItemProperty "$SysPrefix\Services\EpiSensorRpc\Parameters" -Name AutoAttach -ErrorAction SilentlyContinue).AutoAttach
        if ($autoAtt -eq 1) { Add-Check 'EpiSensorRpc AutoAttach' 'PASS' 'AutoAttach=1 (ADSP sensors / auto-rotation enabled)' }
        else { Add-Check 'EpiSensorRpc AutoAttach' 'WARN' "AutoAttach=$autoAtt (set to 1 for accelerometer & auto-rotation)" }
    }
    $ss = (Get-ItemProperty "$SysPrefix\Control\Power" -Name SleepStudyDisabled -ErrorAction SilentlyContinue).SleepStudyDisabled
    if ($ss -eq 1) { Add-Check 'SleepStudyDisabled' 'PASS' 'SleepStudyDisabled=1 (avoids 0xA0/0x605)' }
    else { Add-Check 'SleepStudyDisabled' 'FAIL' "SleepStudyDisabled=$ss, expected 1" }

    $hib = (Get-ItemProperty "$SysPrefix\Control\Power" -Name HibernateEnabled -ErrorAction SilentlyContinue).HibernateEnabled
    if ($hib -eq 0) { Add-Check 'HibernateEnabled' 'PASS' 'HibernateEnabled=0 (avoids low-battery S4 BugCheck 0x124)' }
    else { Add-Check 'HibernateEnabled' 'WARN' "HibernateEnabled=$hib (run powercfg /h off to avoid S4 0x124)" }

    $hboot = (Get-ItemProperty "$SysPrefix\Control\Session Manager\Power" -Name HiberbootEnabled -ErrorAction SilentlyContinue).HiberbootEnabled
    if ($hboot -eq 0) { Add-Check 'HiberbootEnabled' 'PASS' 'HiberbootEnabled=0 (Fast Startup disabled for clean UFS shutdown)' }
    else { Add-Check 'HiberbootEnabled' 'WARN' "HiberbootEnabled=$hboot (0 recommended for UFS cache safety)" }

    $ddn = (Get-ItemProperty "$SysPrefix\Control\FileSystem" -Name DisableDeleteNotify -ErrorAction SilentlyContinue).DisableDeleteNotify
    if ($ddn -eq 1) { Add-Check 'UFS DisableDeleteNotify' 'PASS' 'DisableDeleteNotify=1 (OS SCSI UNMAP/TRIM disabled)' }
    else { Add-Check 'UFS DisableDeleteNotify' 'WARN' "DisableDeleteNotify=$ddn (1 recommended via fsutil behavior set DisableDeleteNotify NTFS 1)" }

    $slate = (Get-ItemProperty "$SysPrefix\Control\PriorityControl" -Name ConvertibleSlateMode -ErrorAction SilentlyContinue).ConvertibleSlateMode
    if ($slate -eq 0) { Add-Check 'ConvertibleSlateMode' 'PASS' 'ConvertibleSlateMode=0 (tablet mode / auto-rotation ready)' }
    else { Add-Check 'ConvertibleSlateMode' 'WARN' "ConvertibleSlateMode=$slate (0 recommended for Windows 11 auto-rotation)" }

    $col01Base = "$SysPrefix\Enum\HID\CONVERTEDDEVICE&COL01"
    if (Test-Path $col01Base) {
        $c1 = Get-ChildItem $col01Base -ErrorAction SilentlyContinue | Select-Object -First 1
        $c1Cf = if ($c1) { (Get-ItemProperty $c1.PSPath -Name ConfigFlags -ErrorAction SilentlyContinue).ConfigFlags } else { $null }
        if ($c1Cf -band 1) {
            Add-Check 'ButtonConverter COL01' 'PASS' 'ConfigFlags=1 (virtual keyboard disabled; auto touch keyboard works)'
        } else {
            Add-Check 'ButtonConverter COL01' 'WARN' 'ConfigFlags=0 (virtual HID keyboard may suppress Windows 11 auto touch keyboard)'
        }
    }

    # 8. SAM PwdLastSet (offline check if mounted)
    if ($SamPrefix) {
        $usersPath = "$SamPrefix\Domains\Account\Users"
        if (-not (Test-Path $usersPath)) { $usersPath = "$SamPrefix\SAM\Domains\Account\Users" }
        if (Test-Path $usersPath) {
            $zeroRids = @()
            Get-ChildItem $usersPath -ErrorAction SilentlyContinue | ForEach-Object {
                if ($_.PSChildName -match '^[0-9A-Fa-f]{8}$') {
                    $rid = [Convert]::ToInt32($_.PSChildName, 16)
                    if ($rid -ge 1000) {
                        $f = (Get-ItemProperty $_.PSPath -Name F -ErrorAction SilentlyContinue).F
                        if ($f -and $f.Length -ge 0x20) {
                            $ts = [BitConverter]::ToInt64($f, 0x18)
                            if ($ts -eq 0) { $zeroRids += $_.PSChildName }
                        }
                    }
                }
            }
            if ($zeroRids.Count -eq 0) { Add-Check 'SAM PwdLastSet' 'PASS' 'All user RIDs >= 1000 have non-zero PwdLastSet' }
            else { Add-Check 'SAM PwdLastSet' 'FAIL' ("PwdLastSet=0 on RIDs: " + ($zeroRids -join ', ') + ' (blocks WinRM / AutoAdminLogon)') }
        }
    }

    # 9. Online PnP checks (CPUs, Epinephrine, core I/O, optional OSS drivers, USB-C, Battery)
    if ($IsOnline) {
        $cpus = (Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors
        Add-Check 'CPU Cores' ($(if ($cpus -eq 8) { 'PASS' } else { 'WARN' })) "LogicalProcessors=$cpus"

        $allPnp = @(Get-PnpDevice)

        $epi = $allPnp | Where-Object { $_.InstanceId -eq 'ACPI\VEN_AKAT&DEV_0001&SUBSYS_IDP07325&REV_0118\0' } | Select-Object -First 1
        if ($epi) {
            $ver = (Get-PnpDeviceProperty -InstanceId $epi.InstanceId -KeyName 'DEVPKEY_Device_DriverVersion').Data
            $st = if ($epi.Status -eq 'OK' -and $ver -like '20.*') { 'PASS' } else { 'FAIL' }
            Add-Check 'Akatsuki Epinephrine' $st "Status=$($epi.Status) Version=$ver Name=$($epi.FriendlyName)"
        } else {
            Add-Check 'Akatsuki Epinephrine' 'WARN' 'ACPI\AKAT0001 not present (using pre-v33-akat DSDT?)'
        }

        foreach ($dev in @(
            @{ Label = 'Touch (FT3680)';  Match = 'ACPI\FTSX3680\0';              Required = $true },
            @{ Label = 'Bluetooth UART';  Match = 'ACPI\QCOM0A6B\*';              Required = $true },
            @{ Label = 'Wi-Fi (WCN6750)'; Match = 'WPSS\VEN_QCOM&DEV_0A28*';      Required = $true },
            @{ Label = 'USB-C UCSI';      Match = 'ACPI\QCOM0AA4\*';              Required = $false },
            @{ Label = 'USB-C Role URS0'; Match = 'ACPI\QCOM0A8B\*';              Required = $false }
        )) {
            $found = $allPnp | Where-Object { $_.InstanceId -like $dev.Match } | Select-Object -First 1
            if ($found -and $found.Status -eq 'OK') {
                Add-Check $dev.Label 'PASS' "Status=OK ($($found.FriendlyName))"
            } elseif ($found) {
                Add-Check $dev.Label ($(if ($dev.Required) { 'FAIL' } else { 'WARN' })) "Status=$($found.Status) ($($found.InstanceId))"
            } else {
                Add-Check $dev.Label ($(if ($dev.Required) { 'FAIL' } else { 'WARN' })) "Device not found ($($dev.Match))"
            }
        }

        # USB Host xHCI (URS\*&HOST*): when unplugged, URS0 is OK while xHCI is absent or Status=Unknown (CM_PROB_PHANTOM)
        $urs0 = $allPnp | Where-Object { $_.InstanceId -like 'ACPI\QCOM0A8B\*' } | Select-Object -First 1
        $urs0Ok = ($null -ne $urs0 -and $urs0.Status -eq 'OK')
        $xhci = $allPnp | Where-Object { $_.InstanceId -like 'URS\*&HOST*' } | Sort-Object {
            if ($_.Status -eq 'OK') { 0 } elseif ($_.Status -eq 'Error') { 1 } else { 2 }
        } | Select-Object -First 1
        if ($xhci -and $xhci.Status -eq 'OK') {
            Add-Check 'USB Host xHCI' 'PASS' "Status=OK ($($xhci.FriendlyName))"
        } elseif ($xhci -and $xhci.Status -eq 'Error') {
            Add-Check 'USB Host xHCI' 'WARN' "Status=$($xhci.Status) Problem=$($xhci.Problem) ($($xhci.InstanceId))"
        } elseif ($urs0Ok -and (-not $xhci -or $xhci.Status -eq 'Unknown')) {
            Add-Check 'USB Host xHCI' 'PASS' 'Idle / no USB-C cable attached (URS0=OK)'
        } elseif ($xhci) {
            Add-Check 'USB Host xHCI' 'WARN' "Status=$($xhci.Status) ($($xhci.InstanceId))"
        } else {
            Add-Check 'USB Host xHCI' 'WARN' 'Device not found (URS\*&HOST*)'
        }

        # OSS QUPv3 drivers (spacewar-qup: EpiI2c, EpiI2cSpb, EpiUart, EpiGpi, EpiSpi)
        foreach ($qup in @(
            @{ Label = 'QUPv3 I2C (EpiI2c)';        Service = 'EpiI2c' },
            @{ Label = 'QUPv3 I2C SPB (EpiI2cSpb)'; Service = 'EpiI2cSpb' },
            @{ Label = 'QUPv3 UART (EpiUart)';      Service = 'EpiUart' },
            @{ Label = 'QUPv3 GPI DMA (EpiGpi)';    Service = 'EpiGpi' },
            @{ Label = 'QUPv3 SPI (EpiSpi)';        Service = 'EpiSpi' }
        )) {
            $devs = @($allPnp | Where-Object { $_.Service -eq $qup.Service })
            if ($devs.Count -eq 0) {
                Add-Check $qup.Label 'WARN' 'Not installed (optional OSS QUPv3 driver)'
                continue
            }
            $ok = @($devs | Where-Object { $_.Status -eq 'OK' })
            $disabled = @($devs | Where-Object { $_.Status -ne 'OK' -and ("$($_.Problem)" -eq 'CM_PROB_DISABLED' -or "$($_.Problem)" -eq '22') })
            $fault = @($devs | Where-Object { $_.Status -ne 'OK' -and -not ("$($_.Problem)" -eq 'CM_PROB_DISABLED' -or "$($_.Problem)" -eq '22') })
            $verTarget = if ($ok.Count -gt 0) { $ok[0] } else { $devs[0] }
            $ver = (Get-PnpDeviceProperty -InstanceId $verTarget.InstanceId -KeyName 'DEVPKEY_Device_DriverVersion' -ErrorAction SilentlyContinue).Data
            $verStr = if ($ver) { " Version=$ver" } else { '' }
            if ($fault.Count -gt 0) {
                $faultDesc = ($fault | ForEach-Object { "$($_.InstanceId)($($_.Status)/$($_.Problem))" }) -join ', '
                Add-Check $qup.Label 'FAIL' "Faults: $faultDesc$verStr"
            } elseif ($ok.Count -gt 0) {
                $disStr = if ($disabled.Count -gt 0) { ", $($disabled.Count) disabled" } else { '' }
                Add-Check $qup.Label 'PASS' "Status=OK ($($ok.Count) active$disStr)$verStr"
            } else {
                Add-Check $qup.Label 'WARN' "All $($disabled.Count) instance(s) disabled$verStr"
            }
        }

        # Windows Hello Fingerprint (spacewar-fingerprint: SpacewarFpWbdi + WBF EngineAdapter + FOD overlay)
        $fpDev = $allPnp | Where-Object { $_.Service -eq 'SpacewarFpWbdi' -or $_.InstanceId -like 'ROOT\BIOMETRIC\*' } | Sort-Object { $_.Status -ne 'OK' } | Select-Object -First 1
        if ($fpDev) {
            $fpVer = (Get-PnpDeviceProperty -InstanceId $fpDev.InstanceId -KeyName 'DEVPKEY_Device_DriverVersion' -ErrorAction SilentlyContinue).Data
            $fpVerStr = if ($fpVer) { " Version=$fpVer" } else { '' }
            if ($fpDev.Status -eq 'OK') {
                Add-Check 'Fingerprint (SpacewarFpWbdi)' 'PASS' "Status=OK$fpVerStr ($($fpDev.FriendlyName))"
            } else {
                Add-Check 'Fingerprint (SpacewarFpWbdi)' 'FAIL' "Status=$($fpDev.Status)$fpVerStr ($($fpDev.InstanceId))"
            }

            $engineDll = Join-Path $env:SystemRoot 'System32\WinBioPlugIns\SpacewarEngineAdapter.dll'
            $hasDll = Test-Path $engineDll
            $wbfDbPath = "$SysPrefix\Services\WbioSrvc\Databases\{7C4A8E10-9F5B-4B6D-8E2A-314159265359}"
            $wbfDbProps = Get-ItemProperty $wbfDbPath -ErrorAction SilentlyContinue
            $hasWbfDb = ($null -ne $wbfDbProps) -and (-not [string]::IsNullOrWhiteSpace([string]$wbfDbProps.Format))
            $wbioSvc = Get-Service -Name 'WbioSrvc' -ErrorAction SilentlyContinue
            $fodSvc  = Get-Service -Name 'SpacewarFodOverlay' -ErrorAction SilentlyContinue
            $wbioSt  = if ($wbioSvc) { [string]$wbioSvc.Status } else { 'Missing' }
            $fodSt   = if ($fodSvc)  { [string]$fodSvc.Status }  else { 'Missing' }

            $fpMissing = @()
            if (-not $hasDll)   { $fpMissing += 'SpacewarEngineAdapter.dll missing' }
            if (-not $hasWbfDb) { $fpMissing += 'WBF DB key/Format missing' }
            if ($fpMissing.Count -gt 0) {
                Add-Check 'Fingerprint WBF & FOD' 'FAIL' (($fpMissing -join '; ') + " (WbioSrvc=$wbioSt, SpacewarFodOverlay=$fodSt)")
            } elseif ($wbioSt -ne 'Running' -or $fodSt -ne 'Running') {
                Add-Check 'Fingerprint WBF & FOD' 'WARN' "EngineAdapter + WBF DB present, but WbioSrvc=$wbioSt, SpacewarFodOverlay=$fodSt"
            } else {
                Add-Check 'Fingerprint WBF & FOD' 'PASS' 'EngineAdapter + WBF DB + WbioSrvc=Running + SpacewarFodOverlay=Running'
            }
        } else {
            Add-Check 'Fingerprint (SpacewarFpWbdi)' 'WARN' 'Not installed (optional OSS driver)'
        }

        # Optional independent OSS drivers (EpiAudio, EpiGlyph, EpiSensorRpc, EpiSensors, EpiHaptics, EpiPmicGlink, EpiPort, EpiFlash, EpiCamAvs, EpiVenus, EpiCdsp, EpiNpu, EpiGnss, EpiNfc, EpiIpa, EpiMbb)
        foreach ($oss in @(
            @{ Label = 'Audio (EpiAudio)';         Test = { param($d) $d.Service -eq 'EpiAudio' -or $d.InstanceId -like 'ROOT\EPIAUDIO*' } },
            @{ Label = 'Glyph (EpiGlyph)';         Test = { param($d) $d.Service -eq 'EpiGlyph' -or $d.FriendlyName -like '*EpiGlyph*' } },
            @{ Label = 'Sensors (EpiSensorRpc)';   Test = { param($d) $d.Service -eq 'EpiSensorRpc' } },
            @{ Label = 'Sensors (EpiSensors)';     Test = { param($d) $d.InstanceId -like 'ROOT\SENSOR\*' -or $d.FriendlyName -like '*EpiSensors*' } },
            @{ Label = 'Haptics (EpiHaptics)';     Test = { param($d) $d.Service -eq 'EpiHaptics' } },
            @{ Label = 'PMIC GLINK (QCOM0A8E)';    Test = { param($d) $d.InstanceId -like 'ACPI\QCOM0A8E*' } },
            @{ Label = 'USB-C/Power (EpiPort)';    Test = { param($d) $d.Service -eq 'EpiPort' } },
            @{ Label = 'Flash LED (EpiFlash)';     Test = { param($d) $d.Service -eq 'EpiFlash' } },
            @{ Label = 'Cameras (EpiCamAvs)';      Test = { param($d) $d.Service -eq 'EpiCamAvs' } },
            @{ Label = 'Video VPU (EpiVenus)';     Test = { param($d) $d.Service -eq 'EpiVenus' } },
            @{ Label = 'CDSP (EpiCdsp)';           Test = { param($d) $d.Service -eq 'EpiCdsp' } },
            @{ Label = 'NPU (EpiNpu)';             Test = { param($d) $d.Service -eq 'EpiNpu' } },
            @{ Label = 'GNSS (EpiGnss)';           Test = { param($d) $d.InstanceId -like 'ACPI\QCOM0A6C*' } },
            @{ Label = 'NFC (EpiNfc)';             Test = { param($d) $d.InstanceId -like 'ACPI\NXP1001*' } },
            @{ Label = 'Modem IPA (EpiIpa)';       Test = { param($d) $d.Service -eq 'EpiIpa' } },
            @{ Label = 'Modem MBB (EpiMbb)';       Test = { param($d) $d.Service -eq 'EpiMbb' } }
        )) {
            $found = $allPnp | Where-Object { & $oss.Test $_ } | Select-Object -First 1
            if ($found -and $found.Status -eq 'OK') {
                Add-Check $oss.Label 'PASS' "Status=OK ($($found.FriendlyName))"
            } elseif ($found) {
                Add-Check $oss.Label 'FAIL' "Status=$($found.Status) ($($found.InstanceId))"
            } else {
                Add-Check $oss.Label 'WARN' 'Not installed (optional OSS driver)'
            }
        }

        $bat = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($bat) {
            Add-Check 'Battery (ADSP)' 'PASS' "Charge=$($bat.EstimatedChargeRemaining)% Status=$($bat.BatteryStatus) Voltage=$($bat.DesignVoltage)mV"
        } else {
            Add-Check 'Battery (ADSP)' 'WARN' 'Win32_Battery absent (requires DSDT v35+ & ADSP enabled)'
        }
    }

    return $results
}

$rows = $null
if ($OfflineWinRoot) {
    $winRoot = $OfflineWinRoot.TrimEnd('\')
    $sysHive = Join-Path $winRoot 'Windows\System32\config\SYSTEM'
    $samHive = Join-Path $winRoot 'Windows\System32\config\SAM'
    if (-not (Test-Path $sysHive)) { throw "SYSTEM hive not found: $sysHive" }
    $bcdStore = if ($OfflineEspRoot) { Join-Path ($OfflineEspRoot.TrimEnd('\')) 'EFI\Microsoft\Boot\BCD' } else { '' }

    & reg.exe load HKLM\SW_DOC_SYS $sysHive | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Failed to load offline SYSTEM hive (run as Administrator)' }
    $samLoaded = $false
    if (Test-Path $samHive) {
        & reg.exe load HKLM\SW_DOC_SAM $samHive | Out-Null
        if ($LASTEXITCODE -eq 0) { $samLoaded = $true }
    }
    try {
        $sel = Get-ItemProperty 'HKLM:\SW_DOC_SYS\Select'
        $csName = 'ControlSet{0:D3}' -f [int]$sel.Default
        $rows = & $checkCore "HKLM:\SW_DOC_SYS\$csName" $bcdStore ($(if ($samLoaded) { 'HKLM:\SW_DOC_SAM' } else { '' })) $false
    } finally {
        [gc]::Collect()
        Start-Sleep -Milliseconds 300
        if ($samLoaded) { & reg.exe unload HKLM\SW_DOC_SAM | Out-Null }
        & reg.exe unload HKLM\SW_DOC_SYS | Out-Null
    }
} elseif ($Local) {
    $rows = & $checkCore 'HKLM:\SYSTEM\CurrentControlSet' '' '' $true
} elseif ($ComputerName) {
    $sessionArgs = @{ ComputerName = $ComputerName }
    if ($CredentialXml) { $sessionArgs['Credential'] = Import-Clixml $CredentialXml }
    $s = New-PSSession @sessionArgs
    try {
        $rows = Invoke-Command -Session $s -ScriptBlock $checkCore -ArgumentList 'HKLM:\SYSTEM\CurrentControlSet', '', '', $true
    } finally {
        Remove-PSSession $s
    }
} else {
    throw 'Specify -ComputerName <ip>, -Local, or -OfflineWinRoot <drive>'
}

$rows | Format-Table Status, Check, Detail -AutoSize
$fails = @($rows | Where-Object { $_.Status -eq 'FAIL' }).Count
$warns = @($rows | Where-Object { $_.Status -eq 'WARN' }).Count
Write-Host ("Summary: {0} PASS, {1} WARN, {2} FAIL" -f (@($rows | Where-Object { $_.Status -eq 'PASS' }).Count), $warns, $fails)
if ($fails -gt 0) { exit 1 }
exit 0
