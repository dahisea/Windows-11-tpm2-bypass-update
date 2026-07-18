@echo off
powershell -NoProfile -ExecutionPolicy Bypass -Command "$batPath='%~f0'; iex ((Get-Content -LiteralPath $batPath -Raw) -replace '(?s)^.*?REM PS_START\r?\n','')"
exit /b
REM PS_START

function Test-Administrator {
    $currentUser = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal   = [Security.Principal.WindowsPrincipal]$currentUser
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-Administrator)) {
    Write-Host "Not running as Administrator. Requesting elevation..." -ForegroundColor Cyan
    Start-Process -FilePath $batPath -Verb RunAs
    exit
}

Write-Host "Administrator privileges confirmed. Continuing..." -ForegroundColor Green
Start-Sleep -Milliseconds 500

function Write-Section {
    param (
        [Parameter(Mandatory)][string]$Text,
        [string]$Color = "White"
    )
    $lines     = $Text -split "`n"
    $maxLength = ($lines | Measure-Object -Property Length -Maximum).Maximum
    $border    = "#" * ($maxLength + 4)
    Write-Host ""
    Write-Host $border -ForegroundColor $Color
    foreach ($line in $lines) {
        Write-Host ("# " + $line.PadRight($maxLength) + " #") -ForegroundColor $Color
    }
    Write-Host $border -ForegroundColor $Color
    Write-Host ""
}

function Set-RegistryValueForced {
    param (
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Type,
        [Parameter(Mandatory)][object]$Value
    )
    try {
        if (-not (Test-Path -Path $Path)) {
            New-Item -Path $Path -Force | Out-Null
        }
        Set-ItemProperty -Path $Path -Name $Name -Value $Value -Type $Type -Force
        Write-Host "  [OK] $Name" -ForegroundColor DarkGreen
    }
    catch {
        Write-Host "  [FAIL] $Name : $($_.Exception.Message)" -ForegroundColor Red
    }
}

Write-Section -Text "Windows 11 Upgrade Hardware Requirement Bypass" -Color Cyan

Write-Section -Text "Step 1: Clearing old upgrade failure records" -Color Yellow
$pathsToRemove = @(
    "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\CompatMarkers",
    "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Shared",
    "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\TargetVersionUpgradeExperienceIndicators"
)
foreach ($p in $pathsToRemove) {
    if (Test-Path -Path $p) {
        Remove-Item -Path $p -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "  [Removed] $p" -ForegroundColor DarkGreen
    } else {
        Write-Host "  [Skipped] $p (not found)" -ForegroundColor DarkGray
    }
}
Write-Host "Cleanup complete." -ForegroundColor Green

Write-Section -Text "Step 2: Simulating hardware compatibility" -Color Yellow
Set-RegistryValueForced `
    -Path  "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\HwReqChk" `
    -Name  "HwReqChkVars" `
    -Type  "MultiString" `
    -Value @(
        "SQ_SecureBootCapable=TRUE",
        "SQ_SecureBootEnabled=TRUE",
        "SQ_TpmVersion=2",
        "SQ_RamMB=8192"
    )
Write-Host "Hardware compatibility values applied." -ForegroundColor Green

Write-Section -Text "Step 3: Allowing upgrades on unsupported TPM / CPU" -Color Yellow
Set-RegistryValueForced `
    -Path  "HKLM:\SYSTEM\Setup\MoSetup" `
    -Name  "AllowUpgradesWithUnsupportedTPMOrCPU" `
    -Type  "DWord" `
    -Value 1
Write-Host "Upgrade policy for unsupported hardware enabled." -ForegroundColor Green

Write-Section -Text "Step 4: Setting upgrade eligibility flag" -Color Yellow
Set-RegistryValueForced `
    -Path  "HKCU:\Software\Microsoft\PCHC" `
    -Name  "UpgradeEligibility" `
    -Type  "DWord" `
    -Value 1
Write-Host "Eligibility flag set." -ForegroundColor Green

Write-Section -Text "All steps completed! You can now run the Windows 11 Upgrade Assistant." -Color Cyan
Write-Host "Press any key to exit..." -ForegroundColor Gray
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
