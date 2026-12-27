<#
.SYNOPSIS
    Checks Windows servers discovered from Active Directory and remediates common issues.

.DESCRIPTION
    For every enabled server in the target OU that is reachable over WinRM, in parallel:
      - Disk:     if free space on C: is below the threshold, removes files older than 3 days
                  from C:\Windows\Temp and reports how much space was recovered.
      - Services: if a critical service is stopped, starts it and verifies it is running.
      - Memory:   reports RAM usage.

    Supports -WhatIf: shows what would be remediated without changing anything.

.PARAMETER SearchBase
    Distinguished name of the OU that holds the servers.

.PARAMETER DiskThresholdPercent
    Clean C:\Windows\Temp when free space on C: drops below this percentage.

.PARAMETER CriticalServices
    Services that must be running.

.PARAMETER IncludeLocalHost
    Also process the machine running the script (e.g. the domain controller).

.EXAMPLE
    .\Invoke-FleetRemediation.ps1 -IncludeLocalHost -WhatIf
    Dry run - report only.

.EXAMPLE
    .\Invoke-FleetRemediation.ps1 -SearchBase "OU=Servers,DC=lab,DC=local" -DiskThresholdPercent 20

.NOTES
    Requires: RSAT ActiveDirectory module, WinRM on targets, local admin rights on targets.
#>
[CmdletBinding(SupportsShouldProcess)]
param (
    [string]$SearchBase = "OU=Servers,DC=lab,DC=local",
    [ValidateRange(1, 99)]
    [int]$DiskThresholdPercent = 15,
    [string[]]$CriticalServices = @("w32time", "LanmanServer"),
    [switch]$IncludeLocalHost
)

Import-Module ActiveDirectory -ErrorAction Stop

# --- 1. Dynamic discovery from AD -------------------------------------------
Write-Host "Discovering servers in $SearchBase ..." -ForegroundColor Cyan
try {
    [array]$ADServers = Get-ADComputer -Filter 'Enabled -eq $true' -SearchBase $SearchBase -ErrorAction Stop |
        Select-Object -ExpandProperty DNSHostName
}
catch {
    Write-Error "Failed to query Active Directory. Check that the OU exists and the ActiveDirectory module is installed. $_"
    return
}

if ($IncludeLocalHost) {
    $LocalFqdn = [System.Net.Dns]::GetHostEntry($env:COMPUTERNAME).HostName
    if ($ADServers -notcontains $LocalFqdn) { $ADServers += $LocalFqdn }
}

if (-not $ADServers) {
    Write-Warning "No enabled computers found in $SearchBase."
    return
}

# --- 2. Skip unreachable hosts so they do not slow the run --------------------
$OnlineServers  = @()
$OfflineServers = @()
foreach ($Server in $ADServers) {
    if (Test-WSMan -ComputerName $Server -ErrorAction SilentlyContinue) { $OnlineServers += $Server }
    else { $OfflineServers += $Server }
}

if ($OfflineServers) {
    Write-Warning "Not reachable over WinRM, skipped: $($OfflineServers -join ', ')"
}
if (-not $OnlineServers) {
    Write-Error "No servers are reachable."
    return
}

# -WhatIf is evaluated locally and passed into the remote block
$DryRun = -not $PSCmdlet.ShouldProcess(($OnlineServers -join ', '), "Remediate disk space and critical services")

# --- 3. Remediation block (runs on every target in parallel) -----------------
$ActionBlock = {
    param ($Threshold, $ServicesList, $DryRun)

    $Report = [PSCustomObject]@{
        ComputerName  = $env:COMPUTERNAME
        FreeSpaceC_GB = 0
        FreePercentC  = 0
        DiskAction    = "None"
        RAM_UsagePct  = 0
        ServiceAlerts = @()
        ServicesFixed = @()
    }

    # Disk C:
    $DriveC  = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"
    $FreePct = [math]::Round(($DriveC.FreeSpace / $DriveC.Size) * 100, 1)
    $Report.FreeSpaceC_GB = [math]::Round($DriveC.FreeSpace / 1GB, 2)
    $Report.FreePercentC  = $FreePct

    if ($FreePct -lt $Threshold) {
        $Old = @(Get-ChildItem -Path "C:\Windows\Temp" -Recurse -Force -File -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-3) })
        $SizeMB = [math]::Round((($Old | Measure-Object Length -Sum).Sum) / 1MB, 1)

        if ($DryRun) {
            $Report.DiskAction = "WhatIf: would remove $($Old.Count) files ($SizeMB MB)"
        }
        else {
            $Old | Remove-Item -Force -ErrorAction SilentlyContinue
            $Report.DiskAction = "Cleaned $SizeMB MB from C:\Windows\Temp"
        }
    }

    # RAM
    $OS = Get-CimInstance Win32_OperatingSystem
    $Report.RAM_UsagePct = [math]::Round((($OS.TotalVisibleMemorySize - $OS.FreePhysicalMemory) / $OS.TotalVisibleMemorySize) * 100, 1)

    # Services - restart and VERIFY
    foreach ($Svc in $ServicesList) {
        $ServiceObj = Get-Service -Name $Svc -ErrorAction SilentlyContinue
        if (-not $ServiceObj) {
            $Report.ServiceAlerts += "$Svc (Not Found)"
            continue
        }
        if ($ServiceObj.Status -ne "Running") {
            $Report.ServiceAlerts += "$Svc (Down)"
            if ($DryRun) {
                $Report.ServicesFixed += "$Svc (WhatIf: would start)"
                continue
            }
            try {
                Start-Service -Name $Svc -ErrorAction Stop
                $ServiceObj.WaitForStatus('Running', [TimeSpan]::FromSeconds(30))
                $Report.ServicesFixed += "$Svc (Restarted)"
            }
            catch {
                $Report.ServicesFixed += "$Svc (FAILED: $($_.Exception.Message))"
            }
        }
    }

    $Report
}

# --- 4. Parallel execution ---------------------------------------------------------
Write-Host "Running against: $($OnlineServers -join ', ') ..." -ForegroundColor Green

$Results = Invoke-Command -ComputerName $OnlineServers -ScriptBlock $ActionBlock `
    -ArgumentList $DiskThresholdPercent, $CriticalServices, $DryRun `
    -ErrorAction SilentlyContinue -ErrorVariable RemoteErrors

foreach ($Err in $RemoteErrors) {
    Write-Warning "Remote error on $($Err.TargetObject): $($Err.Exception.Message)"
}

$Results | Select-Object ComputerName, FreeSpaceC_GB, FreePercentC, DiskAction, RAM_UsagePct,
    @{ N = 'ServiceAlerts'; E = { $_.ServiceAlerts -join ', ' } },
    @{ N = 'Remediation';   E = { $_.ServicesFixed -join ', ' } } |
    Format-Table -AutoSize -Wrap
