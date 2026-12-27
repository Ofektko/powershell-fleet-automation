# Stand-ins, so the tests run without Active Directory, WinRM or real servers.
# A command that does not exist on the test machine needs a definition before Pester can mock it.
$Stubs = @{
    'Get-ADComputer'  = { param($Filter, $SearchBase) }
    'Test-WSMan'      = { [CmdletBinding()] param($ComputerName) }
    'Get-CimInstance' = { [CmdletBinding()] param([Parameter(Position = 0)]$ClassName, $Filter) }
    'Get-Service'     = { [CmdletBinding()] param($Name) }
    'Start-Service'   = { [CmdletBinding()] param($Name) }
}
foreach ($Name in $Stubs.Keys) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        Set-Item -Path "function:global:$Name" -Value $Stubs[$Name]
    }
}
if (-not $env:COMPUTERNAME) { $env:COMPUTERNAME = 'TESTHOST' }

# A healthy server: every test changes only the detail it is about.
function Set-HealthyServerMock {
    Mock Import-Module { }
    Mock Write-Host { }
    Mock Get-ADComputer { [PSCustomObject]@{ DNSHostName = 'SERVER1.lab.local' } }
    Mock Test-WSMan { $true }

    # Run the remote block here instead of on another machine.
    Mock Invoke-Command { & $ScriptBlock @ArgumentList }

    Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' } {
        [PSCustomObject]@{
            LastBootUpTime         = (Get-Date).AddDays(-2)
            TotalVisibleMemorySize = 1000
            FreePhysicalMemory     = 750
        }
    }
    Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_LogicalDisk' } {
        [PSCustomObject]@{ FreeSpace = 60GB; Size = 100GB }
    }
    Mock Get-Service { [PSCustomObject]@{ Name = "$Name"; Status = 'Running' } }
}
