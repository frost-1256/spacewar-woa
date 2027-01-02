# SPDX-License-Identifier: MIT
# Export critical non-secret Windows on ARM (spacewar / SM7325) platform registry keys
# and driver/service inventory from a working phone (online via WinRM, locally on the phone,
# or offline from a Gadget-mounted Windows volume) so a clean 22H2/26H2 reinstall restores
# Wi-Fi, Bluetooth, Touch, ADSP/CDSP Class metadata, Sensors, UFS Guard, and Akatsuki
# Epinephrine on the first boot.
#
# Never exports user passwords, SAM secrets, private keys, or proprietary driver binaries.
#
# Usage (from PC over WinRM):
#   powershell -ExecutionPolicy Bypass -File spacewar-backup.ps1 -ComputerName <PHONE_IP> -CredentialXml "$env:USERPROFILE\phone_cred.xml" -OutDir "C:\backups\spacewar-latest"
# Usage (offline from PC with phone Windows mounted at R: and ESP at Y:):
#   powershell -ExecutionPolicy Bypass -File spacewar-backup.ps1 -OfflineWinRoot R:\ -OfflineEspRoot Y:\ -OutDir "C:\backups\spacewar-20270102"
# Usage (directly on the phone in an Administrator PowerShell):
#   powershell -ExecutionPolicy Bypass -File spacewar-backup.ps1 -Local -OutDir "C:\spacewar-backup"

param(
    [string]$ComputerName,
    [string]$CredentialXml,
    [switch]$Local,
    [string]$OfflineWinRoot,
    [string]$OfflineEspRoot,
    [Parameter(Mandatory = $true)]
    [string]$OutDir
)

$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$OutDir = (Resolve-Path $OutDir).Path

function Export-RegKeySafe {
    param([string]$RegPath, [string]$DestFile)
    $null = & reg.exe query $RegPath 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Key not found (skipped): $RegPath"
        return $false
    }
    & reg.exe export $RegPath $DestFile /y | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "reg export failed for $RegPath" }
    return $true
}

function Resolve-AcpiClassSubkeyLocal {
    param([string]$SysPsRoot, [string]$AcpiId)
    $enumPath = "$SysPsRoot\Enum\ACPI\$AcpiId"
    if (-not (Test-Path $enumPath)) { return $null }
    $inst = Get-ChildItem $enumPath -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $inst) { return $null }
    $drvRel = (Get-ItemProperty $inst.PSPath -Name Driver -ErrorAction SilentlyContinue).Driver
    if ([string]::IsNullOrWhiteSpace($drvRel)) { return $null }
    $classPs = "$SysPsRoot\Control\Class\$drvRel"
    if (-not (Test-Path $classPs)) { return $null }
    $hasPropOrSub = {
        param([string]$BasePs, [string]$Name)
        if (Test-Path (Join-Path $BasePs $Name)) { return $true }
        $p = Get-ItemProperty $BasePs -Name $Name -ErrorAction SilentlyContinue
        return ($null -ne $p -and $null -ne $p.$Name)
    }
    return [ordered]@{
        ps_path                        = $classPs
        reg_path                       = ($classPs -replace '^HKLM:\\', 'HKLM\')
        driver                         = $drvRel
        has_interfaces                 = (& $hasPropOrSub $classPs 'Interfaces')
        has_manu                       = (& $hasPropOrSub $classPs 'MANU')
        has_rpe_restarting_client_list = (& $hasPropOrSub $classPs 'RPE_RestartingClientList')
        wait_for_vol_startup_app_complete = (Get-ItemProperty "$($inst.PSPath)\Device Parameters" -Name WaitForVolStartupAppComplete -ErrorAction SilentlyContinue).WaitForVolStartupAppComplete
    }
}

$trackedServices = @(
    'qci2c', 'cnghwassist', 'QcTrEE', 'qcwlan7325', 'qcsubsys7325', 'Epinephrine', 'ft3680', 'SpacewarTouch', 'qcdxkm7325',
    'EpiI2c', 'EpiI2cSpb', 'EpiUart', 'EpiGpi', 'EpiSpi', 'EpiPort', 'EpiPmicGlink', 'EpiGlyph', 'EpiHaptics',
    'EpiFlash', 'EpiCamAvs', 'EpiCam', 'EpiSensorRpc', 'EpiSensors', 'EpiAudio', 'SpacewarFpWbdi', 'SpacewarFodOverlay', 'WbioSrvc',
    'EpiUfsGuard', 'EpiVenus', 'EpiCdsp', 'EpiNpu', 'EpiGnss', 'EpiNfc', 'EpiIpa', 'EpiMbb', 'EpiRmtfsMem', 'SpacewarModem'
)

if ($OfflineWinRoot) {
    $winRoot = $OfflineWinRoot.TrimEnd('\')
    $sysHive = Join-Path $winRoot 'Windows\System32\config\SYSTEM'
    if (-not (Test-Path $sysHive)) { throw "SYSTEM hive not found: $sysHive" }

    $mount = 'HKLM\SW_BAK_SYS'
    & reg.exe load $mount $sysHive | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Failed to load offline SYSTEM hive (run as Administrator)" }
    try {
        $sel = Get-ItemProperty 'HKLM:\SW_BAK_SYS\Select'
        $csName = 'ControlSet{0:D3}' -f [int]$sel.Default
        $cs = "$mount\$csName"
        $csPs = "HKLM:\SW_BAK_SYS\$csName"
        Write-Host "Offline backup using $csName from $sysHive"

        $exported = @()
        $fixedExports = @(
            @{ Key = "$cs\Services\QcTrEE\Parameters";       File = 'qctree_params.reg' },
            @{ Key = "$cs\Enum\ACPI\QCOM06E0";               File = 'pilc_qcom06e0.reg' },
            @{ Key = "$cs\Enum\ACPI\QCOM0AE2";               File = 'wpss_qcom0ae2.reg' },
            @{ Key = "$cs\Enum\ACPI\QCOM0A20";               File = 'ssdd_qcom0a20.reg' },
            @{ Key = "$cs\Services\EpiSensorRpc\Parameters"; File = 'episensorrpc_params.reg' }
        )
        foreach ($item in $fixedExports) {
            if (Export-RegKeySafe $item.Key (Join-Path $OutDir $item.File)) {
                $exported += $item.File
            }
        }

        # Export WLAN Net class subkey (non-secret driver/fwVersion settings)
        $netClass = "$csPs\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}"
        $wlanSub = Get-ChildItem $netClass -ErrorAction SilentlyContinue | Where-Object {
            $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
            $p -and ($p.DriverDesc -match 'Qualcomm|WCN6750|FastConnect' -or $p.fwVersion)
        } | Select-Object -First 1
        if ($wlanSub) {
            $wlanReg = $wlanSub.Name -replace '^HKEY_LOCAL_MACHINE', 'HKLM'
            if (Export-RegKeySafe $wlanReg (Join-Path $OutDir 'wlan_net_class.reg')) {
                $exported += 'wlan_net_class.reg'
            }
        }

        # Export 26H2-critical ADSP (QCOM0A1B) & CDSP (QCOM0AB0) Class subkeys (Interfaces/MANU/RPE_RestartingClientList)
        $adspClass = Resolve-AcpiClassSubkeyLocal $csPs 'QCOM0A1B'
        if ($adspClass -and (Export-RegKeySafe $adspClass.reg_path (Join-Path $OutDir 'adsp_class.reg'))) {
            $exported += 'adsp_class.reg'
        }
        $cdspClass = Resolve-AcpiClassSubkeyLocal $csPs 'QCOM0AB0'
        if ($cdspClass -and (Export-RegKeySafe $cdspClass.reg_path (Join-Path $OutDir 'cdsp_class.reg'))) {
            $exported += 'cdsp_class.reg'
        }

        # Normalize mount prefix back to CurrentControlSet in exported .reg files so they are portable.
        foreach ($f in $exported) {
            $p = Join-Path $OutDir $f
            if (Test-Path $p) {
                $txt = Get-Content -Path $p -Raw -Encoding Unicode
                $txt = $txt -replace [regex]::Escape("HKEY_LOCAL_MACHINE\SW_BAK_SYS\$csName"), 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet'
                Set-Content -Path $p -Value $txt -Encoding Unicode -NoNewline
            }
        }

        if ($OfflineEspRoot) {
            $bcd = Join-Path ($OfflineEspRoot.TrimEnd('\')) 'EFI\Microsoft\Boot\BCD'
            if (Test-Path $bcd) {
                & bcdedit.exe /store $bcd /enum all | Out-File (Join-Path $OutDir 'bcd_enum.txt') -Encoding utf8
            }
        }

        $diskClass = "$csPs\Control\Class\{4d36e967-e325-11ce-bfc1-08002be10318}"
        $diskLowerFilters = (Get-ItemProperty $diskClass -Name LowerFilters -ErrorAction SilentlyContinue).LowerFilters

        $meta = [ordered]@{
            captured_at        = (Get-Date -Format o)
            mode               = 'offline'
            control_set        = $csName
            exported_reg_files = $exported
            disabled_acpi_devices = @(
                Get-ChildItem "$csPs\Enum\ACPI" -Recurse -Depth 2 -ErrorAction SilentlyContinue | ForEach-Object {
                    $cf = (Get-ItemProperty $_.PSPath -Name ConfigFlags -ErrorAction SilentlyContinue).ConfigFlags
                    if ($cf -band 1) {
                        [ordered]@{
                            instance     = ($_.Name -replace ("^" + [regex]::Escape("HKEY_LOCAL_MACHINE\SW_BAK_SYS\$csName\Enum\")), '')
                            config_flags = $cf
                        }
                    }
                }
            )
            services = @(
                foreach ($svc in $trackedServices) {
                    $sp = Get-ItemProperty "$csPs\Services\$svc" -ErrorAction SilentlyContinue
                    if ($sp) { [ordered]@{ name = $svc; start = $sp.Start; image = $sp.ImagePath } }
                }
            )
            adsp_class = if ($adspClass) {
                [ordered]@{
                    driver                            = $adspClass.driver
                    has_interfaces                    = $adspClass.has_interfaces
                    has_manu                          = $adspClass.has_manu
                    has_rpe_restarting_client_list    = $adspClass.has_rpe_restarting_client_list
                    wait_for_vol_startup_app_complete = $adspClass.wait_for_vol_startup_app_complete
                }
            } else { $null }
            cdsp_class = if ($cdspClass) {
                [ordered]@{
                    driver                         = $cdspClass.driver
                    has_interfaces                 = $cdspClass.has_interfaces
                    has_rpe_restarting_client_list = $cdspClass.has_rpe_restarting_client_list
                }
            } else { $null }
            episensorrpc_auto_attach  = (Get-ItemProperty "$csPs\Services\EpiSensorRpc\Parameters" -Name AutoAttach -ErrorAction SilentlyContinue).AutoAttach
            disk_drive_lower_filters  = if ($null -ne $diskLowerFilters) { @($diskLowerFilters) } else { @() }
            prevent_device_encryption = (Get-ItemProperty "$csPs\Control\BitLocker" -Name PreventDeviceEncryption -ErrorAction SilentlyContinue).PreventDeviceEncryption
            disable_delete_notify     = (Get-ItemProperty "$csPs\Control\FileSystem" -Name DisableDeleteNotify -ErrorAction SilentlyContinue).DisableDeleteNotify
            hibernate_enabled         = (Get-ItemProperty "$csPs\Control\Power" -Name HibernateEnabled -ErrorAction SilentlyContinue).HibernateEnabled
            hiberboot_enabled         = (Get-ItemProperty "$csPs\Control\Session Manager\Power" -Name HiberbootEnabled -ErrorAction SilentlyContinue).HiberbootEnabled
            sleep_study_disabled      = (Get-ItemProperty "$csPs\Control\Power" -Name SleepStudyDisabled -ErrorAction SilentlyContinue).SleepStudyDisabled
            wlan_fw_version           = if ($wlanSub) { (Get-ItemProperty $wlanSub.PSPath -Name fwVersion -ErrorAction SilentlyContinue).fwVersion } else { $null }
        }
        $meta | ConvertTo-Json -Depth 6 | Out-File (Join-Path $OutDir 'manifest.json') -Encoding utf8
    } finally {
        [gc]::Collect()
        Start-Sleep -Milliseconds 300
        & reg.exe unload $mount | Out-Null
    }
    Write-Host "Offline backup complete: $OutDir"
    exit 0
}

$onlineScript = {
    param([string]$TempDir)
    $ErrorActionPreference = 'Stop'
    New-Item -ItemType Directory -Force -Path $TempDir | Out-Null

    function Resolve-AcpiClassSubkey {
        param([string]$AcpiId)
        $enumPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\ACPI\$AcpiId"
        if (-not (Test-Path $enumPath)) { return $null }
        $inst = Get-ChildItem $enumPath -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $inst) { return $null }
        $drvRel = (Get-ItemProperty $inst.PSPath -Name Driver -ErrorAction SilentlyContinue).Driver
        if ([string]::IsNullOrWhiteSpace($drvRel)) { return $null }
        $classPs = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$drvRel"
        if (-not (Test-Path $classPs)) { return $null }
        $hasPropOrSub = {
            param([string]$BasePs, [string]$Name)
            if (Test-Path (Join-Path $BasePs $Name)) { return $true }
            $p = Get-ItemProperty $BasePs -Name $Name -ErrorAction SilentlyContinue
            return ($null -ne $p -and $null -ne $p.$Name)
        }
        return [ordered]@{
            ps_path                        = $classPs
            reg_path                       = "HKLM\SYSTEM\CurrentControlSet\Control\Class\$drvRel"
            driver                         = $drvRel
            has_interfaces                 = (& $hasPropOrSub $classPs 'Interfaces')
            has_manu                       = (& $hasPropOrSub $classPs 'MANU')
            has_rpe_restarting_client_list = (& $hasPropOrSub $classPs 'RPE_RestartingClientList')
            wait_for_vol_startup_app_complete = (Get-ItemProperty "$($inst.PSPath)\Device Parameters" -Name WaitForVolStartupAppComplete -ErrorAction SilentlyContinue).WaitForVolStartupAppComplete
        }
    }

    $exports = @(
        @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Services\QcTrEE\Parameters';       File = 'qctree_params.reg' },
        @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Enum\ACPI\QCOM06E0';               File = 'pilc_qcom06e0.reg' },
        @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Enum\ACPI\QCOM0AE2';               File = 'wpss_qcom0ae2.reg' },
        @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Enum\ACPI\QCOM0A20';               File = 'ssdd_qcom0a20.reg' },
        @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Services\EpiSensorRpc\Parameters'; File = 'episensorrpc_params.reg' }
    )
    $exported = @()
    foreach ($item in $exports) {
        $null = & reg.exe query $item.Key 2>&1
        if ($LASTEXITCODE -eq 0) {
            & reg.exe export $item.Key (Join-Path $TempDir $item.File) /y | Out-Null
            if ($LASTEXITCODE -eq 0) { $exported += $item.File }
        }
    }

    # Export WLAN Net class subkey (non-secret driver/fwVersion settings)
    $netClass = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
    $wlanSub = Get-ChildItem $netClass -ErrorAction SilentlyContinue | Where-Object {
        $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
        $p -and ($p.DriverDesc -match 'Qualcomm|WCN6750|FastConnect' -or $p.fwVersion)
    } | Select-Object -First 1
    if ($wlanSub) {
        $regPath = $wlanSub.Name -replace '^HKEY_LOCAL_MACHINE', 'HKLM'
        & reg.exe export $regPath (Join-Path $TempDir 'wlan_net_class.reg') /y | Out-Null
        if ($LASTEXITCODE -eq 0) { $exported += 'wlan_net_class.reg' }
    }

    # Export 26H2-critical ADSP (QCOM0A1B) & CDSP (QCOM0AB0) Class subkeys (Interfaces/MANU/RPE_RestartingClientList)
    $adspClass = Resolve-AcpiClassSubkey 'QCOM0A1B'
    if ($adspClass) {
        & reg.exe export $adspClass.reg_path (Join-Path $TempDir 'adsp_class.reg') /y | Out-Null
        if ($LASTEXITCODE -eq 0) { $exported += 'adsp_class.reg' }
    }
    $cdspClass = Resolve-AcpiClassSubkey 'QCOM0AB0'
    if ($cdspClass) {
        & reg.exe export $cdspClass.reg_path (Join-Path $TempDir 'cdsp_class.reg') /y | Out-Null
        if ($LASTEXITCODE -eq 0) { $exported += 'cdsp_class.reg' }
    }

    # Capture BCD, disabled devices, key services, PnP driver inventory, UFS Guard & Power/SleepStudy state
    & bcdedit.exe /enum all | Out-File (Join-Path $TempDir 'bcd_enum.txt') -Encoding utf8
    & pnputil.exe /enum-drivers | Out-File (Join-Path $TempDir 'pnputil_drivers.txt') -Encoding utf8

    $diskClass = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e967-e325-11ce-bfc1-08002be10318}'
    $diskLowerFilters = (Get-ItemProperty $diskClass -Name LowerFilters -ErrorAction SilentlyContinue).LowerFilters

    $meta = [ordered]@{
        captured_at = (Get-Date -Format o)
        mode        = 'online'
        os_version  = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' | Select-Object ProductName, DisplayVersion, CurrentBuild, UBR)
        cpus        = (Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors
        exported_reg_files = $exported
        disabled_acpi_devices = @(
            Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\ACPI' -Recurse -Depth 2 -ErrorAction SilentlyContinue | ForEach-Object {
                $cf = (Get-ItemProperty $_.PSPath -Name ConfigFlags -ErrorAction SilentlyContinue).ConfigFlags
                if ($cf -band 1) {
                    [ordered]@{
                        instance     = ($_.Name -replace '^HKEY_LOCAL_MACHINE\\SYSTEM\\CurrentControlSet\\Enum\\', '')
                        config_flags = $cf
                    }
                }
            }
        )
        services = @(
            foreach ($svc in @(
                'qci2c', 'cnghwassist', 'QcTrEE', 'qcwlan7325', 'qcsubsys7325', 'Epinephrine', 'ft3680', 'SpacewarTouch', 'qcdxkm7325',
                'EpiI2c', 'EpiI2cSpb', 'EpiUart', 'EpiGpi', 'EpiSpi', 'EpiPort', 'EpiPmicGlink', 'EpiGlyph', 'EpiHaptics',
                'EpiFlash', 'EpiCamAvs', 'EpiCam', 'EpiSensorRpc', 'EpiSensors', 'EpiAudio', 'SpacewarFpWbdi', 'SpacewarFodOverlay', 'WbioSrvc',
                'EpiUfsGuard', 'EpiVenus', 'EpiCdsp', 'EpiNpu', 'EpiGnss', 'EpiNfc', 'EpiIpa', 'EpiMbb', 'EpiRmtfsMem', 'SpacewarModem'
            )) {
                $sp = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$svc" -ErrorAction SilentlyContinue
                if ($sp) { [ordered]@{ name = $svc; start = $sp.Start; image = $sp.ImagePath } }
            }
        )
        adsp_class = if ($adspClass) {
            [ordered]@{
                driver                            = $adspClass.driver
                has_interfaces                    = $adspClass.has_interfaces
                has_manu                          = $adspClass.has_manu
                has_rpe_restarting_client_list    = $adspClass.has_rpe_restarting_client_list
                wait_for_vol_startup_app_complete = $adspClass.wait_for_vol_startup_app_complete
            }
        } else { $null }
        cdsp_class = if ($cdspClass) {
            [ordered]@{
                driver                         = $cdspClass.driver
                has_interfaces                 = $cdspClass.has_interfaces
                has_rpe_restarting_client_list = $cdspClass.has_rpe_restarting_client_list
            }
        } else { $null }
        episensorrpc_auto_attach  = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\EpiSensorRpc\Parameters' -Name AutoAttach -ErrorAction SilentlyContinue).AutoAttach
        disk_drive_lower_filters  = if ($null -ne $diskLowerFilters) { @($diskLowerFilters) } else { @() }
        prevent_device_encryption = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\BitLocker' -Name PreventDeviceEncryption -ErrorAction SilentlyContinue).PreventDeviceEncryption
        disable_delete_notify     = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name DisableDeleteNotify -ErrorAction SilentlyContinue).DisableDeleteNotify
        hibernate_enabled         = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -Name HibernateEnabled -ErrorAction SilentlyContinue).HibernateEnabled
        hiberboot_enabled         = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -Name HiberbootEnabled -ErrorAction SilentlyContinue).HiberbootEnabled
        sleep_study_disabled      = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -Name SleepStudyDisabled -ErrorAction SilentlyContinue).SleepStudyDisabled
        wlan_fw_version           = if ($wlanSub) { (Get-ItemProperty $wlanSub.PSPath -Name fwVersion -ErrorAction SilentlyContinue).fwVersion } else { $null }
        epinephrine_version       = (Get-PnpDeviceProperty -InstanceId 'ACPI\VEN_AKAT&DEV_0001&SUBSYS_IDP07325&REV_0118\0' -KeyName 'DEVPKEY_Device_DriverVersion' -ErrorAction SilentlyContinue).Data
    }
    $meta | ConvertTo-Json -Depth 6 | Out-File (Join-Path $TempDir 'manifest.json') -Encoding utf8
    Write-Output ("EXPORTED: " + ($exported -join ', '))
}

if ($Local) {
    & $onlineScript $OutDir
    Write-Host "Local backup complete: $OutDir"
    exit 0
}

if (-not $ComputerName) {
    throw 'Specify -ComputerName <ip>, -Local, or -OfflineWinRoot <drive>'
}

$sessionArgs = @{ ComputerName = $ComputerName }
if ($CredentialXml) {
    $sessionArgs['Credential'] = Import-Clixml $CredentialXml
}
$s = New-PSSession @sessionArgs
$remoteTmp = 'C:\spacewar_backup_tmp'
try {
    Invoke-Command -Session $s -ScriptBlock $onlineScript -ArgumentList $remoteTmp
    Copy-Item -FromSession $s -Path "$remoteTmp\*" -Destination $OutDir -Force
    Invoke-Command -Session $s -ScriptBlock { param($d) Remove-Item -Recurse -Force $d -ErrorAction SilentlyContinue } -ArgumentList $remoteTmp
} finally {
    Remove-PSSession $s
}

Write-Host "Remote backup complete: $OutDir"
Get-ChildItem $OutDir | Format-Table Name, Length, LastWriteTime -AutoSize
