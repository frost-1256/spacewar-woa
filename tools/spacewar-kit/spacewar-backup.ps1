# SPDX-License-Identifier: MIT
# Export critical non-secret Windows on ARM (spacewar / SM7325) platform registry keys
# and driver inventory from a working phone (online via WinRM, locally on the phone,
# or offline from a Gadget-mounted Windows volume) so a clean reinstall restores Wi-Fi,
# Bluetooth, Touch, and Akatsuki Epinephrine on the first boot.
#
# Never exports user passwords, SAM secrets, private keys, or proprietary driver binaries.
#
# Usage (from PC over WinRM):
#   powershell -ExecutionPolicy Bypass -File spacewar-backup.ps1 -ComputerName <PHONE_IP> -CredentialXml "$env:USERPROFILE\phone_cred.xml" -OutDir "C:\backups\spacewar-latest"
# Usage (offline from PC with phone Windows mounted at R: and ESP at Y:):
#   powershell -ExecutionPolicy Bypass -File spacewar-backup.ps1 -OfflineWinRoot R:\ -OfflineEspRoot Y:\ -OutDir "C:\backups\spacewar-20261225"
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
        Write-Host "Offline backup using $csName from $sysHive"

        Export-RegKeySafe "$cs\Services\QcTrEE\Parameters" (Join-Path $OutDir 'qctree_params.reg') | Out-Null
        Export-RegKeySafe "$cs\Enum\ACPI\QCOM06E0" (Join-Path $OutDir 'pilc_qcom06e0.reg') | Out-Null
        Export-RegKeySafe "$cs\Enum\ACPI\QCOM0AE2" (Join-Path $OutDir 'wpss_qcom0ae2.reg') | Out-Null
        Export-RegKeySafe "$cs\Enum\ACPI\QCOM0A20" (Join-Path $OutDir 'ssdd_qcom0a20.reg') | Out-Null

        # Normalize mount prefix back to CurrentControlSet in exported .reg files so they are portable.
        foreach ($f in @('qctree_params.reg', 'pilc_qcom06e0.reg', 'wpss_qcom0ae2.reg', 'ssdd_qcom0a20.reg')) {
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

    $exports = @(
        @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Services\QcTrEE\Parameters'; File = 'qctree_params.reg' },
        @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Enum\ACPI\QCOM06E0';         File = 'pilc_qcom06e0.reg' },
        @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Enum\ACPI\QCOM0AE2';         File = 'wpss_qcom0ae2.reg' },
        @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Enum\ACPI\QCOM0A20';         File = 'ssdd_qcom0a20.reg' }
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

    # Capture BCD, disabled devices, key services, PnP driver inventory, and Power/SleepStudy state
    & bcdedit.exe /enum all | Out-File (Join-Path $TempDir 'bcd_enum.txt') -Encoding utf8
    & pnputil.exe /enum-drivers | Out-File (Join-Path $TempDir 'pnputil_drivers.txt') -Encoding utf8

    $meta = [ordered]@{
        captured_at = (Get-Date -Format o)
        os_version  = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' | Select-Object ProductName, DisplayVersion, CurrentBuild, UBR)
        cpus        = (Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors
        exported_reg_files = $exported
        disabled_acpi_devices = @(
            Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\ACPI' -Recurse -Depth 2 -ErrorAction SilentlyContinue | ForEach-Object {
                $cf = (Get-ItemProperty $_.PSPath -Name ConfigFlags -ErrorAction SilentlyContinue).ConfigFlags
                if ($cf -band 1) {
                    [ordered]@{
                        instance = ($_.Name -replace '^HKEY_LOCAL_MACHINE\\SYSTEM\\CurrentControlSet\\Enum\\', '')
                        config_flags = $cf
                    }
                }
            }
        )
        services = @(
            foreach ($svc in @(
                'qci2c', 'cnghwassist', 'QcTrEE', 'qcwlan7325', 'qcsubsys7325', 'Epinephrine', 'ft3680', 'SpacewarTouch', 'qcdxkm7325',
                'EpiI2c', 'EpiI2cSpb', 'EpiUart', 'EpiGpi', 'EpiSpi', 'EpiPort', 'EpiPmicGlink', 'EpiGlyph', 'EpiHaptics',
                'EpiFlash', 'EpiCamAvs', 'EpiSensorRpc', 'EpiAudio', 'SpacewarFpWbdi', 'SpacewarFodOverlay', 'WbioSrvc'
            )) {
                $sp = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$svc" -ErrorAction SilentlyContinue
                if ($sp) { [ordered]@{ name = $svc; start = $sp.Start; image = $sp.ImagePath } }
            }
        )
        sleep_study_disabled = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -Name SleepStudyDisabled -ErrorAction SilentlyContinue).SleepStudyDisabled
        wlan_fw_version = if ($wlanSub) { (Get-ItemProperty $wlanSub.PSPath -Name fwVersion -ErrorAction SilentlyContinue).fwVersion } else { $null }
        epinephrine_version = (Get-PnpDeviceProperty -InstanceId 'ACPI\VEN_AKAT&DEV_0001&SUBSYS_IDP07325&REV_0118\0' -KeyName 'DEVPKEY_Device_DriverVersion' -ErrorAction SilentlyContinue).Data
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
