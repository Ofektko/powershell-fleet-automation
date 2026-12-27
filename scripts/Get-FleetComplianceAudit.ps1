<#
.SYNOPSIS
    Read-only health and pending-reboot audit of Windows servers discovered from Active Directory.

.DESCRIPTION
    1. Discovers enabled computer objects in a target OU (dynamic - no hard-coded server list).
    2. Filters out hosts that are not reachable over WinRM.
    3. Runs the audit in parallel on all hosts with Invoke-Command (WinRM fan-out).
    4. Collects: uptime, free disk on C:, RAM usage, pending-reboot state (and which trigger),
       stopped or missing critical services, and clock skew against the auditing host.
    5. Prints a summary table and exports a timestamped CSV report.

    The script changes nothing on the target servers.

.PARAMETER SearchBase
    Distinguished name of the OU that holds the servers.

.PARAMETER LogDirectory
    Folder for the CSV reports. Created if missing.

.PARAMETER CriticalServices
    Service names that must be running. A name that is not installed on a server is reported as "(Not Found)".

.PARAMETER IncludeLocalHost
    Also audit the machine running the script (e.g. the domain controller).

.EXAMPLE
    .\Get-FleetComplianceAudit.ps1 -SearchBase "OU=Servers,DC=lab,DC=local" -IncludeLocalHost

.NOTES
    Requires: RSAT ActiveDirectory module, WinRM enabled on targets, rights to run remote commands.
#>
[CmdletBinding()]
param (
    [string]$SearchBase = "OU=Servers,DC=lab,DC=local",
    [string]$LogDirectory = "$PSScriptRoot\..\Logs",
    [string[]]$CriticalServices = @("w32time", "LanmanServer"),
    [switch]$IncludeLocalHost
)

Import-Module ActiveDirectory -ErrorAction Stop

# --- 1. Prepare report path --------------------------------------------------
if (-not (Test-Path $LogDirectory)) {
    New-Item -Path $LogDirectory -ItemType Directory -Force | Out-Null
}
$Timestamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
$LogFile   = Join-Path $LogDirectory "FleetAudit_$Timestamp.csv"

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "   Fleet Health & Pending-Reboot Audit"                      -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

# --- 2. Dynamic discovery from AD -------------------------------------------
Write-Host "[*] Discovering servers in $SearchBase ..." -ForegroundColor Gray
[array]$TargetServers = Get-ADComputer -Filter 'Enabled -eq $true' -SearchBase $SearchBase |
    Select-Object -ExpandProperty DNSHostName

if ($IncludeLocalHost) {
    $LocalFqdn = [System.Net.Dns]::GetHostEntry($env:COMPUTERNAME).HostName
    if ($TargetServers -notcontains $LocalFqdn) { $TargetServers += $LocalFqdn }
}

if (-not $TargetServers) {
    Write-Warning "No enabled computers found in $SearchBase."
    return
}
Write-Host "[*] Found: $($TargetServers -join ', ')" -ForegroundColor Cyan

# --- 3. Reachability (WinRM, not ICMP - ping is often blocked by firewall) ---
[array]$OnlineServers = foreach ($Srv in $TargetServers) {
    if (Test-WSMan -ComputerName $Srv -ErrorAction SilentlyContinue) {
        $Srv
    }
    else {
        Write-Warning "$Srv is not reachable over WinRM - skipped."
    }
}

if (-not $OnlineServers) {
    Write-Error "No servers are reachable over WinRM."
    return
}

# --- 4. Audit block (runs on every target in parallel) -----------------------
$AuditBlock = {
    param ($ServicesList)

    # a. Pending reboot - the three standard registry indicators
    $RebootTriggers = @()
    if (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending") {
        $RebootTriggers += "CBS"
    }
    if (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired") {
        $RebootTriggers += "WindowsUpdate"
    }
    $RenameOp = Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager" `
        -Name "PendingFileRenameOperations" -ErrorAction SilentlyContinue
    if ($RenameOp.PendingFileRenameOperations) {
        $RebootTriggers += "FileRename"
    }

    # b. Resources (CIM)
    $OS         = Get-CimInstance Win32_OperatingSystem
    $UptimeDays = [math]::Round(((Get-Date) - $OS.LastBootUpTime).TotalDays, 1)
    $RamPct     = [math]::Round((($OS.TotalVisibleMemorySize - $OS.FreePhysicalMemory) / $OS.TotalVisibleMemorySize) * 100, 1)

    $DiskC       = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"
    $FreePercent = [math]::Round(($DiskC.FreeSpace / $DiskC.Size) * 100, 1)

    # c. Critical services - a service that is not installed is reported too, never skipped in silence
    $Stopped = foreach ($Svc in $ServicesList) {
        $ServiceObj = Get-Service -Name $Svc -ErrorAction SilentlyContinue
        if (-not $ServiceObj) { "$Svc (Not Found)" }
        else { $ServiceObj | Where-Object { $_.Status -ne "Running" } | ForEach-Object { $_.Name } }
    }

    [PSCustomObject]@{
        ComputerName    = $env:COMPUTERNAME
        UptimeDays      = $UptimeDays
        FreePercentC    = $FreePercent
        RAM_UsagePct    = $RamPct
        PendingReboot   = [bool]$RebootTriggers
        RebootTriggers  = if ($RebootTriggers) { $RebootTriggers -join ";" } else { "None" }
        StoppedServices = if ($Stopped) { $Stopped -join ";" } else { "None" }
        RemoteTimeUtc   = (Get-Date).ToUniversalTime()
    }
}

Write-Host "[*] Running parallel audit against: $($OnlineServers -join ', ') ..." -ForegroundColor Yellow

$AuditData = Invoke-Command -ComputerName $OnlineServers -ScriptBlock $AuditBlock `
    -ArgumentList (, $CriticalServices) -ThrottleLimit 32 `
    -ErrorAction SilentlyContinue -ErrorVariable RemoteErrors

foreach ($Err in $RemoteErrors) {
    Write-Warning "Remote error on $($Err.TargetObject): $($Err.Exception.Message)"
}

# --- 5. Clock skew vs. auditing host (Kerberos fails above 5 minutes) --------
$LocalUtc = (Get-Date).ToUniversalTime()
$Report = $AuditData | Select-Object ComputerName, UptimeDays, FreePercentC, RAM_UsagePct,
    PendingReboot, RebootTriggers, StoppedServices,
    @{ N = 'ClockSkewSec'; E = { [math]::Round(($_.RemoteTimeUtc - $LocalUtc).TotalSeconds) } },
    @{ N = 'AuditTimestamp'; E = { $Timestamp } }

# --- 6. Output -----------------------------------------------------------------
Write-Host "`n[V] Fleet audit results:" -ForegroundColor Green
$Report | Format-Table -AutoSize

$Report | Export-Csv -Path $LogFile -NoTypeInformation -Encoding UTF8
Write-Host "[V] Report saved to: $LogFile`n" -ForegroundColor Green
