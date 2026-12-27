BeforeAll {
    . "$PSScriptRoot/TestHelpers.ps1"
    $Script = "$PSScriptRoot/../scripts/Get-FleetComplianceAudit.ps1"

    # Runs the audit and returns the rows of the CSV report it wrote.
    function Invoke-Audit {
        param([hashtable]$Parameters = @{})
        $LogDirectory = Join-Path $TestDrive ([guid]::NewGuid())
        & $Script -LogDirectory $LogDirectory @Parameters -WarningAction SilentlyContinue | Out-Null
        Get-ChildItem $LogDirectory -Filter *.csv | ForEach-Object { Import-Csv $_.FullName }
    }
}

Describe 'Get-FleetComplianceAudit' {
    BeforeEach {
        Set-HealthyServerMock
        Mock Test-Path -ParameterFilter { "$Path" -like 'HKLM:*' } { $false }
        Mock Get-ItemProperty { }
    }

    It 'reports a healthy server' {
        $Row = Invoke-Audit
        $Row.FreePercentC    | Should -Be 60
        $Row.RAM_UsagePct    | Should -Be 25
        $Row.UptimeDays      | Should -Be 2
        $Row.PendingReboot   | Should -Be 'False'
        $Row.RebootTriggers  | Should -Be 'None'
        $Row.StoppedServices | Should -Be 'None'
    }

    Context 'critical services' {
        It 'names a stopped service' {
            Mock Get-Service -ParameterFilter { $Name -eq 'w32time' } { [PSCustomObject]@{ Name = 'w32time'; Status = 'Stopped' } }
            (Invoke-Audit).StoppedServices | Should -Be 'w32time'
        }

        It 'reports a service that is not installed, instead of staying silent' {
            Mock Get-Service -ParameterFilter { $Name -eq 'NoSuchService' } { }
            (Invoke-Audit @{ CriticalServices = 'w32time', 'NoSuchService' }).StoppedServices |
                Should -Be 'NoSuchService (Not Found)'
        }

        It 'lists a stopped and a missing service together' {
            Mock Get-Service -ParameterFilter { $Name -eq 'w32time' } { [PSCustomObject]@{ Name = 'w32time'; Status = 'Stopped' } }
            Mock Get-Service -ParameterFilter { $Name -eq 'NoSuchService' } { }
            (Invoke-Audit @{ CriticalServices = 'w32time', 'NoSuchService' }).StoppedServices |
                Should -Be 'w32time;NoSuchService (Not Found)'
        }
    }

    Context 'pending reboot' {
        It 'recognises <Trigger>' -ForEach @(
            @{ Trigger = 'CBS'; Key = '*RebootPending' }
            @{ Trigger = 'WindowsUpdate'; Key = '*RebootRequired' }
        ) {
            Mock Test-Path -ParameterFilter { "$Path" -like $Key } { $true }
            $Row = Invoke-Audit
            $Row.PendingReboot  | Should -Be 'True'
            $Row.RebootTriggers | Should -Be $Trigger
        }

        It 'recognises queued file renames' {
            Mock Get-ItemProperty { [PSCustomObject]@{ PendingFileRenameOperations = @('\??\C:\old.tmp', '') } }
            (Invoke-Audit).RebootTriggers | Should -Be 'FileRename'
        }
    }

    It 'skips a server that does not answer over WinRM and audits the rest' {
        Mock Get-ADComputer {
            [PSCustomObject]@{ DNSHostName = 'SERVER1.lab.local' }
            [PSCustomObject]@{ DNSHostName = 'OFFLINE.lab.local' }
        }
        Mock Test-WSMan -ParameterFilter { $ComputerName -eq 'OFFLINE.lab.local' } { }
        Invoke-Audit | Out-Null
        Should -Invoke Invoke-Command -Times 1 -Exactly -ParameterFilter { "$ComputerName" -eq 'SERVER1.lab.local' }
    }
}
