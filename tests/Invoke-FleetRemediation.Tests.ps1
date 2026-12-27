BeforeAll {
    . "$PSScriptRoot/TestHelpers.ps1"
    $Script = "$PSScriptRoot/../scripts/Invoke-FleetRemediation.ps1"

    # Same parameters as the real command. -File exists there only for a real Windows path.
    function Get-ChildItem {
        [CmdletBinding()]
        param($Path, [switch]$Recurse, [switch]$Force, [switch]$File)
    }

    # Runs the remediation and returns its table as text.
    function Invoke-Remediation {
        param([hashtable]$Parameters = @{})
        & $Script @Parameters -Confirm:$false 3>$null | Out-String -Width 400
    }
}

Describe 'Invoke-FleetRemediation' {
    BeforeEach {
        Set-HealthyServerMock
        Mock Start-Service { }
        Mock Remove-Item { }
        Mock Get-ChildItem { }
    }

    It 'changes nothing on a healthy server' {
        Invoke-Remediation | Out-Null
        Should -Invoke Start-Service -Times 0 -Exactly
        Should -Invoke Remove-Item -Times 0 -Exactly
    }

    It 'reports a service that is not installed and does not try to start it' {
        Mock Get-Service { }
        Invoke-Remediation @{ CriticalServices = 'NoSuchService' } | Should -Match 'NoSuchService \(Not Found\)'
        Should -Invoke Start-Service -Times 0 -Exactly
    }

    Context 'a stopped service and a full disk' {
        BeforeEach {
            Mock Get-Service {
                [PSCustomObject]@{ Name = "$Name"; Status = 'Stopped' } |
                    Add-Member -MemberType ScriptMethod -Name WaitForStatus -Value { } -PassThru
            }
            Mock Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_LogicalDisk' } {
                [PSCustomObject]@{ FreeSpace = 5GB; Size = 100GB }
            }
            Mock Get-ChildItem {
                [PSCustomObject]@{ Name = 'old.tmp'; Length = 2MB; LastWriteTime = (Get-Date).AddDays(-10) }
                [PSCustomObject]@{ Name = 'new.tmp'; Length = 9MB; LastWriteTime = Get-Date }
            }
        }

        It 'starts the service' {
            Invoke-Remediation @{ CriticalServices = 'w32time' } | Should -Match 'w32time \(Restarted\)'
            Should -Invoke Start-Service -Times 1 -Exactly
        }

        It 'removes only files older than 3 days' {
            Invoke-Remediation @{ CriticalServices = 'w32time' } | Should -Match 'Cleaned 2 MB'
            Should -Invoke Remove-Item -Times 1 -Exactly
        }

        It 'reports a service that fails to start' {
            Mock Start-Service { throw 'access denied' }
            Invoke-Remediation @{ CriticalServices = 'w32time' } | Should -Match 'w32time \(FAILED: access denied\)'
        }

        It 'only reports with -WhatIf: no service is started and no file is removed' {
            $Output = Invoke-Remediation @{ CriticalServices = 'w32time'; WhatIf = $true }
            $Output | Should -Match 'would start'
            $Output | Should -Match 'would remove 1 files'
            Should -Invoke Start-Service -Times 0 -Exactly
            Should -Invoke Remove-Item -Times 0 -Exactly
        }
    }
}
