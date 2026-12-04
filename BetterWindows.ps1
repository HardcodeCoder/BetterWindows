<#
.SYNOPSIS
    A windows powershell script to tweak and optimize Windows 11

.DESCRIPTION
    Better Windows aims to tweak certain windows settings and components to enhance privacy
    and optimize unnecessary background services and tasks.
    This script is intended to run on Windows 11 Iot Enterprise LTSC or equivalent editions
    that has minimal bloatare as it currently DOES NOT debloats like some other utilities do.

.EXAMPLE
    Run this script in powershell by simply executing it "BetterWiindows.ps1" or,
    Right click on the script and select "Run in powershell"

.NOTES
    Author: HardcodeCoder
    Created: 03 Jan 2025
    Last Modified: 04 December 2026
    Version: 1.1.0
    Required Modules: PowerShell Remoting

.LINK
    https://docs.microsoft.com/en-us/powershell/
#>


# Source helper scripts
$UtilsScript = Join-Path -Path $PSScriptRoot -ChildPath "Utils.ps1"
. $UtilsScript


# Show Better Windows main menu
function Show-MainMenu {
    Clear-Host

    Write-CenteredText " ____       _   _             __        __            _                   " -ForegroundColor Green
    Write-CenteredText "| __ )  ___| |_| |_ ___ _ _   \ \      / (_)_ __   __| | _____      __ ___" -ForegroundColor Green
    Write-CenteredText "|  _ \ / _ \ __| __/ _ \  __\  \ \ /\ / /| |  _  \/ _  |/ _ \ \ /\ / / __/" -ForegroundColor Green
    Write-CenteredText "| |_) |  __/ |_| ||  __/ |      \ V  V / | | | | | (_| | (_) \ V  V /\__ \" -ForegroundColor Green
    Write-CenteredText "|____/ \___|\__|\__\___|_|       \_/\_/  |_|_| |_|\__,_|\___/ \_/\_/ |___/" -ForegroundColor Green
    Write-Host ""

    Write-CenteredText "Warning: This script is intended for Windows 11 Iot Enterprise or equivalent edition" -ForegroundColor Yellow
    Write-Host ""

    Write-CenteredText "========================================================" -ForegroundColor Cyan
    Write-CenteredText "Select one of the options below" -ForegroundColor Cyan
    Write-CenteredText "========================================================" -ForegroundColor Cyan
    Write-Host ""

    Write-CenteredText "Tweaks and optimizations                         Software and packages                    "
    Write-CenteredText "------------------------                         ---------------------                    "
    Write-CenteredText "[1] Apply All tweaks                             [a] Install Chromium browser             "
    Write-CenteredText "[2] Apply optimization tweaks                    [b] Install Windows Terminal             "
    Write-CenteredText "[3] Disable Windows Defender                     [c] Install Winget                       "
    Write-CenteredText "[4] Perform System cleanup                       [d] Install Microsoft Office M365        "
    Write-CenteredText "[5] Apply Better Windows Power Plan                                                       "

    Write-Host ""
    Write-CenteredText "[w] Launch Massgrave Windows Activation script"

    Write-Host ""
    Write-CenteredText "[q] To exit"

    Write-Host ""

    return Read-Host -Prompt "Enter your selection: "
}

# Apply all recommended tweaks
function Invoke-AllTweaks {
    try {
        Invoke-OptimizationTweak

        Write-TaskHeader "Apply Registry tweaks"
        Invoke-RegistryTweak -Config (Join-Path -Path $PSScriptRoot -ChildPath "config\system\tweaks.reg")

        Write-TaskHeader "Apply Service tweaks"
        Invoke-ServiceTweak -Config (Join-Path -Path $PSScriptRoot -ChildPath "config\system\services.json")

        Write-TaskHeader "Apply Schedule task tweaks"
        Invoke-TaskTweak -Config (Join-Path -Path $PSScriptRoot -ChildPath "config\system\tasks.json")

        Disable-WindowsDefender

        Invoke-SystemCleaner

        Invoke-PowerPlanTweak
    }
    catch {
        Write-UnhandledException -Description "Failed to apply all tweaks" -Exception $_.Exception
    }
}

# Apply System tweaks
function Invoke-OptimizationTweak {
    Write-TaskHeader "Apply optimization tweaks"

    try {
        Write-Host "Disabling hibernation"
        powercfg.exe /hibernate off
        Invoke-RegistryTweak -Config (Join-Path -Path $PSScriptRoot -ChildPath "config\power\hibernate.reg")

        Write-Host "Setting legacy boot menu policy"
        bcdedit /set "{current}" bootmenupolicy Legacy | Out-Null

        $ram = (Get-CimInstance -ClassName Win32_PhysicalMemory | Measure-Object -Property Capacity -Sum).Sum / 1kb

        Write-Host "Setting 'SvcHostSplitThresholdInKB' to availablle RAM: $ram"
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\" -Name "SvcHostSplitThresholdInKB" -Value $ram -Type DWord -Force

        Write-Host "Disabling AutoLogger and denying system access"
        $autoLoggerDir = "$env:PROGRAMDATA\Microsoft\Diagnosis\ETLLogs\AutoLogger\"

        if (Test-Path "$autoLoggerDir\AutoLogger-Diagtrack-Listener.etl\") {
            Remove-Item "$autoLoggerDir\AutoLogger-Diagtrack-Listener.etl\"
        }

        icacls $autoLoggerDir /deny "SYSTEM:(OI)(CI)F" | Out-Null

        Write-Host "Disable Windows Defender automatic sample submission"
        Set-MpPreference -SubmitSamplesConsent 2 -ErrorAction SilentlyContinue | Out-Null
    }
    catch {
        Write-UnhandledException -Description "Failed to apply system tweaks" -Exception $_.Exception
    }

    Write-Host ""
}

# Apply registry settings from config file
function Invoke-RegistryTweak {
    param (
        [string]$Config
    )

    Write-Host "Setting registry entries from: $Config" -ForegroundColor Cyan

    Start-Process regedit.exe -ArgumentList "/S $Config" -Wait
    Write-Host "Success"

    Write-Host ""
}

# Configure services to recommended startup type
function Invoke-ServiceTweak {
    param (
        [string]$Config
    )

    try {
        Write-Host "Setting service configurations from: $Config" -ForegroundColor Cyan

        $serviceConfigs = ConvertFrom-JsonFie -Path $Config
        $servicesRegistryPath = "HKLM:\SYSTEM\CurrentControlSet\Services"

        if ($null -eq $serviceConfigs) {
            Write-Warning "No service configuration found in $Config"
            return
        }

        foreach ($serviceConfig in $serviceConfigs) {
            if ($serviceConfig.Start -eq $serviceConfig.Default) {
                continue
            }

            Write-Host "Set service: $($serviceConfig.Name), Startup = $($serviceConfig.Start)"

            $service = Join-Path -Path $servicesRegistryPath -ChildPath $serviceConfig.Name
            $start = if ($serviceConfig.Start -eq 5) { 2 } else { $serviceConfig.Start }

            if (!(Test-Path -Path $service)) {
                continue
            }

            Set-ItemProperty -Path $service -Name "Start" -Value $start  -Type DWord -ErrorAction SilentlyContinue

            if ($serviceConfig.Start -eq 5) {
                Set-ItemProperty -Path $service -Name "DelayedAutoStart" -Value 1 -Type DWord -ErrorAction SilentlyContinue
                continue
            }

            $delayAutoStart = Get-ItemProperty -Path $service -Name "DelayedAutoStart" -ErrorAction SilentlyContinue
            if ($null -ne $delayAutoStart) {
                Set-ItemProperty -Path $service -Name "DelayedAutoStart" -Value 0 -Type DWord -ErrorAction SilentlyContinue
            }
        }
    }
    catch {
        Write-UnhandledException -Description "Failed to set services" -Exception $_.Exception
    }

    Write-Host ""
}

# Configure schedule taks to recommended settiings
function Invoke-TaskTweak {
    param (
        [string]$Config
    )

    try {
        Write-Host "Setting schedule task configurations from: $Config" -ForegroundColor Cyan

        $tasks = ConvertFrom-JsonFie -Path $Config

        if ($null -eq $tasks) {
            Write-Warning "No schedule task found in: $Config"
            return
        }

        foreach ($task in $tasks) {
            Write-Host "Set: $($task.Name), Active = $($task.Active)"

            if ($task.Active) {
                Enable-ScheduledTask -TaskName $task.Name -ErrorAction SilentlyContinue | Out-Null
            }
            else {
                Disable-ScheduledTask -TaskName $task.Name -ErrorAction SilentlyContinue | Out-Null
            }
        }
    }
    catch {
        Write-UnhandledException -Description "Failed to set schedule task" -Exception $_.Exception
    }

    Write-Host ""
}

# Perform sytem cleanup
function Invoke-SystemCleaner {
    [CmdletBinding(SupportsShouldProcess)]
    param()

    Write-TaskHeader "Perform Deep System Cleanup"

    try {
        $usedSpaceBefore = [long](Get-PSDrive C).Free

        # User-level Windows temp and hidden cache paths
        Write-Host "Deleting user temp files and caches"
        $userTargets = @(
            @{ Path = $env:TEMP;                                               Name = 'User Temp' }
            @{ Path = "$env:LOCALAPPDATA\D3DSCache";                           Name = 'DirectX Shader Cache' }
            @{ Path = "$env:LOCALAPPDATA\CrashDumps";                          Name = 'Crash Dumps' }
            @{ Path = "$env:LOCALAPPDATA\Microsoft\Windows\INetCache";         Name = 'Windows INetCache' }
            @{ Path = "$env:LOCALAPPDATA\Microsoft\Windows\WER\ReportArchive"; Name = 'User WER Archive' }
            @{ Path = "$env:LOCALAPPDATA\Microsoft\Windows\WER\ReportQueue";   Name = 'User WER Queue' }
            @{ Path = "$env:LOCALAPPDATA\Microsoft\Windows\WER\Temp";          Name = 'User WER Temp' }
            @{ Path = "$env:LOCALAPPDATA\Microsoft\Windows\Explorer";          Name = 'Explorer Thumb/Icon Cache'; Patterns = @('thumbcache_*.db', 'iconcache_*.db') }
        )
        foreach ($t in $userTargets) {
            $freed = Clear-FolderContents -Path $t.Path -Patterns $t.Patterns
            if ($freed -gt 0) {
                Write-Verbose ("{0}: {1}" -f $t.Name, (Format-ByteSize $freed))
            }
        }

        # System-level Windows caches
        Write-Host "Deleting system temp files and caches"
        $systemTargets = @(
            @{ Path = "$env:SystemRoot\Temp";                                 Name = 'Windows Temp' }
            @{ Path = "$env:SystemRoot\Minidump";                             Name = 'Kernel Minidumps' }
            @{ Path = "$env:ProgramData\Microsoft\Windows\WER\ReportArchive"; Name = 'System WER Archive' }
            @{ Path = "$env:ProgramData\Microsoft\Windows\WER\ReportQueue";   Name = 'System WER Queue' }
            @{ Path = "$env:ProgramData\Microsoft\Windows\WER\Temp";          Name = 'System WER Temp' }
        )
        foreach ($t in $systemTargets) {
            $freed = Clear-FolderContents -Path $t.Path
            if ($freed -gt 0) {
                Write-Verbose ("{0}: {1}" -f $t.Name, (Format-ByteSize $freed))
            }
        }

        # Windows Update download cache
        Write-Host "Clearing windows update download cache"
        $wuPath = "$env:SystemRoot\SoftwareDistribution\Download"
        if (Test-Path -LiteralPath $wuPath) {
            $stopped = @()
            try {
                if (-not $WhatIfPreference) {
                    foreach ($svcName in @('wuauserv', 'bits')) {
                        $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
                        if ($svc -and $svc.Status -eq 'Running') {
                            Stop-Service -Name $svcName -Force -ErrorAction SilentlyContinue
                            $stopped += $svcName
                        }
                    }
                }

                $freed = Clear-FolderContents -Path $wuPath
                if ($freed -gt 0) {
                    Write-Verbose ("Windows Update Cache: {0}" -f (Format-ByteSize $freed))
                }
            } finally {
                foreach ($svcName in $stopped) {
                    Start-Service -Name $svcName -ErrorAction SilentlyContinue
                }
            }
        }

        # Delivery Optimization
        if ((Get-Command Delete-DeliveryOptimizationCache -ErrorAction SilentlyContinue) -and
            $PSCmdlet.ShouldProcess('Delivery Optimization Cache', 'Clear')) {
            Write-Host "Clearing delivery optimizaation cache"
            Delete-DeliveryOptimizationCache -Force -ErrorAction SilentlyContinue | Out-Null
        }

        # DNS caches
        if ((Get-Command Clear-DnsClientCache -ErrorAction SilentlyContinue) -and
            $PSCmdlet.ShouldProcess('DNS Client Cache', 'Flush')) {
            Write-Host "Clearing DNS cache"
            Clear-DnsClientCache -ErrorAction SilentlyContinue
        }

        # Empty Recycle Bin
        if ((Get-Command Clear-RecycleBin -ErrorAction SilentlyContinue) -and
            $PSCmdlet.ShouldProcess('Recycle Bin', 'Empty')) {
            Write-Host 'Clearing recycle bin'
            Clear-RecycleBin -Force -Confirm:$false -ErrorAction SilentlyContinue
        }

        # Windows Disk
        if ($PSCmdlet.ShouldProcess('Drive C:', 'Run cleanmgr.exe (/d C: /verylowdisk)')) {
            Write-Host 'Executing windows disk cleanup'
            Start-Process -FilePath 'cleanmgr.exe' -ArgumentList '/d C: /verylowdisk' -Wait
        }

        # DISM Component Store cleanup & base reset (requires Administrator)
        if ($PSCmdlet.ShouldProcess('Windows Component Store (WinSxS)', 'Run Dism.exe (/StartComponentCleanup /ResetBase)')) {
            Write-Host 'Performing component cleanup and base reset'
            Start-Process -FilePath 'Dism.exe' -ArgumentList '/online /Cleanup-Image /StartComponentCleanup /ResetBase' -Wait
        }

        $usedSpaceAfter = [long](Get-PSDrive C).Free
        $totalFreed = $usedSpaceBefore - $usedSpaceAfter

        Write-Host "Cleanup complete. Reclaimed: $(Format-ByteSize $totalFreed)"
    }
    catch {
        Write-UnhandledException -Description "Failed to complete system cleanup" -Exception $_.Exception
    }

    Write-Host ""
}

# Disable Windows Defender
function Disable-WindowsDefender {
    Write-TaskHeader "Disable Windows Defender"

    Invoke-RegistryTweak -Config $(Join-Path -Path $PSScriptRoot -ChildPath "config\defender\tweaks.reg")
    Invoke-ServiceTweak -Config $(Join-Path -Path $PSScriptRoot -ChildPath "config\defender\services.json")
    Invoke-TaskTweak -Config $(Join-Path -Path $PSScriptRoot -ChildPath "config\defender\tasks.json")

    Write-Host "Successfully disabled Windows Defender"
    Write-Host "Reboot system for changes to take effect"
    Write-Host ""
}

# Apply power plan based on system type
function Invoke-PowerPlanTweak {
    Write-TaskHeader "Apply Better Windows Power Plans"

    try {
        $configFile = if (Test-IsMobileDevice) { "config/power/plan_laptop.json" } else { "config/power/plan_desktop.json" }
        $configFilePath = Join-Path -Path $PSScriptRoot -ChildPath $configFile

        Write-Host "Using power plan profile from: $configFilePath" -ForegroundColor Cyan
        $powerPlanConfigs = ConvertFrom-JsonFie -Path $configFilePath

        if ($null -eq $powerPlanConfigs) {
            Write-Host "No power plan configuration found"
            return
        }

        $planTemplate = if (Test-IsMobileDevice) { "SCHEME_BALANCED" } else { "SCHEME_MIN" }
        $betterPlan = powercfg.exe /duplicatescheme $planTemplate
        $betterPlanId = $betterPlan | Select-String -Pattern "([A-F0-9-]{36})" | ForEach-Object { $_.Matches.Groups[1].Value }
        $betterPlanName = "Better Windows Plan"
        Write-Host "Create $betterPlanName using template: $planTemplate"

        if ($null -eq $betterPlanId) {
            Write-Host "Failed to create a power plan"
            return
        }

        # Grab old better windows power plan guid so we can remove it later
        $oldPowerPlan = powercfg.exe /list | Where-Object {$_ -match $betterPlanName}
        $oldPowerPlanId = $oldPowerPlan | Select-String -Pattern "([A-F0-9-]{36})" | ForEach-Object { $_.Matches.Groups[1].Value }

        powercfg.exe /changename $betterPlanId $betterPlanName
        Write-Host ""

        foreach ($config in $powerPlanConfigs) {
            Write-Host "Processing plan category: $($config.Category)"

            foreach ($setting in $config.Settings) {
                Write-Host "$($setting.Name): $($setting.Description)"
                Write-Host "AC = $($setting.Values.AC); DC = $($setting.Values.DC)"

                powercfg.exe /setacvalueindex $betterPlanId $config.Category $setting.Name $setting.Values.AC
                powercfg.exe /setdcvalueindex $betterPlanId $config.Category $setting.Name $setting.Values.DC
            }

            Write-Host ""
        }

        Write-Host "Activating $betterPlanName ($betterPlanId)"
        powercfg.exe /setactive $betterPlanId

        if ($null -ne $oldPowerPlanId) {
            Write-Host "Removing old $betterPlanName ($oldPowerPlanId)"
            powercfg.exe /delete $oldPowerPlanId
        }

        Write-Host "Success"
    }
    catch {
        Write-UnhandledException -Description "Failed to apply power plan" -Exception $_.Exception
    }

    Write-Host ""
}

# Install Chromium browser
function Install-Chromium {
    Write-TaskHeader "Download and install Chromium"

    try {
        $installer = Join-Path -Path $WorkingDir -ChildPath "mini_installer.sync.exe"
        Invoke-FileDownload -Uri "https://github.com/Hibbiki/chromium-win64/releases/latest/download/mini_installer.exe" -OutFile $installer

        Write-Host "Installing for all users"
        Start-Process -FilePath $installer -ArgumentList "--system-level" -WindowStyle Hidden -Wait
        Write-Host "Successfully installed chromium"
    }
    catch {
        Write-UnhandledException -Description "Failed to install Chromium" -Exception $_.Exception
    }

    Write-Host ""
}

# Installl windows terminal
function Install-WindowsTerminal {
    Write-TaskHeader "Download and install Windows Terminal"

    try {
        Write-Host "Fetching latest (stable) release from: https://github.com/microsoft/terminal/releases/latest"
        $response = Invoke-RestMethod -Uri "https://api.github.com/repos/microsoft/terminal/releases/latest"

        $asset = $response.Assets | Where-Object { $_.Name.EndsWith("8wekyb3d8bbwe.msixbundle") }

        if ($null -eq $asset) {
            Write-Warning "Did not find '*.msixbundle' package in release"
        }
        else {
            $installer = Join-Path -Path $WorkingDir -ChildPath $asset.Name

            Write-Host "Asset found: $($asset.Name), Size = $($asset.Size)"
            Invoke-FileDownload -Uri $asset.Browser_Download_Url -OutFile $installer

            Write-Host "Installing..."
            Add-AppxPackage -Path $installer

            Write-Host "Successfully installed Windows Terminal"
        }
    }
    catch {
        Write-UnhandledException -Description "Failed to install Windows Terminal" -Exception $_.Exception
    }

    Write-Host ""
}

# Install Office Professional Plus 2024
function Install-Office {
    param (
        [string]$Config
    )

    Write-TaskHeader "Install Office M365 Enterprise"

    try {
        Write-Host "Downloading setup files"
        $setupFile = Join-Path -Path $WorkingDir -ChildPath "setup.exe"
        Invoke-FileDownload -Uri "https://officecdn.microsoft.com/pr/wsus/setup.exe" -OutFile $setupFile

        Write-Host "Installing using configuration: $Config"
        Start-Process -FilePath $setupFile -ArgumentList "/configure $Config" -Wait
        Write-Host "Successfully installed office"
    }
    catch {
        Write-UnhandledException -Description "Office installation faied" -Exception $_.Exception
    }

    Write-Host ""
}

# Install Winget
function Install-Winget {
    Write-TaskHeader "Install Winget"

    try {
        $downloadDir = Join-Path -Path $WorkingDir -ChildPath "winget"

        Write-Host "Fetching latest release"
        $response = Invoke-RestMethod -Uri "https://api.github.com/repos/microsoft/winget-cli/releases/latest"
        Write-Host ""

        Write-Host "Downloading assets"
        foreach ($asset in $response.Assets) {
            Write-Host "Name: $($asset.Name), Size: $($asset.Size)"

            Invoke-FileDownload -Uri $asset.Browser_Download_Url -OutFile $(Join-Path -Path $downloadDir -ChildPath $asset.Name)
            Write-Host ""
        }

        $dependenciesZip = Get-ChildItem -Path $downloadDir -Filter *Dependencies.zip | ForEach-Object -MemberName FullName
        $dependenciesDir = Join-Path -Path $downloadDir -ChildPath "dependencies"

        Write-Host "Extracting and installing dependencies"
        Expand-Archive -Path $dependenciesZip -DestinationPath $dependenciesDir -Force

        $dependencies = Join-Path -Path $dependenciesDir -ChildPath "x64" | Get-ChildItem | ForEach-Object -MemberName FullName
        foreach ($dependency in $dependencies) {
            Add-AppxPackage -Path $dependency
        }

        Write-Host "Installing winget"
        $wingetBundle = Get-ChildItem -Path $downloadDir -Filter *8wekyb3d8bbwe.msixbundle | ForEach-Object -MemberName FullName
        Add-AppxPackage -Path $wingetBundle

        Write-Host "Configuring license"
        $license = Get-ChildItem -Path $downloadDir -Filter *License1.xml | ForEach-Object -MemberName FullName
        Add-AppxProvisionedPackage -Online -PackagePath $wingetBundle -LicensePath $license

        Write-Host "Sucessfully installed winget ($(winget.exe -v))"
    }
    catch {
        Write-UnhandledException -Description "Failed to install Winget" -Exception $_.Exception
    }

    Write-Host ""
}

# Launch windows activation script
function Start-ActivationScript {
    Write-TaskHeader "Massgrave Windows Activation Script"

    try {
        $scriptUrl = "https://get.activated.win"

        Write-Host "Fetching script from: $scriptUrl"
        Invoke-RestMethod -Uri $scriptUrl | Invoke-Expression
    }
    catch {
        Write-UnhandledException -Description "Failed to launch windows activation script" -Exception $_.Exception
    }

    Write-Host ""
}

# Script begins here
Invoke-AsAdministrator -ScriptPath $PSCommandPath
Initialize-PowershellWindow

$ProgressPreference = 'SilentlyContinue'
$choice = ''

:menu
while ($choice -ne 'q') {
    $choice = Show-MainMenu
    Write-Host ""

    switch ($choice) {
        "1" { Invoke-AllTweaks }
        "2" { Invoke-OptimizationTweak }
        "3" { Disable-WindowsDefender }
        "4" { Invoke-SystemCleaner }
        "5" { Invoke-PowerPlanTweak }
        "a" { Install-Chromium }
        "b" { Install-WindowsTerminal }
        "c" { Install-Winget }
        "d" { Install-Office -Config $(Join-Path -Path $PSScriptRoot -ChildPath "config\office\Configuration.xml") }
        "w" { Start-ActivationScript }
        "q" { break menu }
        Default {
            $choice = "0"
            Write-Host "Invalid selection"
            Read-Host -Prompt "Press any key to continue..."
        }
    }

    if ($choice -eq "0") {
        continue
    }

    Write-TaskFooter
    Write-Host "All tasks completed"
    Read-Host -Prompt "Press any key to continue..."
}

Remove-WorkingDir
$ProgressPreference = 'Continue'

Write-Host "Good Bye!!!"
Exit