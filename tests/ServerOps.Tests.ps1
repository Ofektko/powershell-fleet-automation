BeforeDiscovery {
    $Tools = (Get-ChildItem "$PSScriptRoot/../ServerOps/Public/*.ps1").BaseName | ForEach-Object { @{ Tool = $_ } }
}

BeforeAll {
    . "$PSScriptRoot/TestHelpers.ps1"
    Import-Module "$PSScriptRoot/../ServerOps/ServerOps.psd1" -Force
}

AfterAll { Remove-Module ServerOps -ErrorAction SilentlyContinue }

Describe 'ServerOps' {
    It 'exports <Tool>, with a description and an example' -ForEach $Tools {
        (Get-Module ServerOps).ExportedFunctions.Keys | Should -Contain $Tool
        $Help = Get-Help $Tool -Full
        $Help.Synopsis | Should -Not -BeNullOrEmpty
        $Help.Synopsis | Should -Not -BeLike "*$Tool*``[*"      # PowerShell prints the syntax when the text is missing
        @($Help.Examples.Example).Count | Should -BeGreaterThan 0
    }

    It 'keeps the internal helper private' {
        (Get-Module ServerOps).ExportedFunctions.Keys | Should -Not -Contain 'Invoke-OpsCommand'
        (Get-OpsTool).Tool | Should -Not -Contain 'Invoke-OpsCommand'
    }

    It 'finds a tool by a word' {
        (Get-OpsTool activation).Tool | Should -Contain 'Get-OpsActivation'
    }

    It 'returns only disks below the limit' {
        Mock -ModuleName ServerOps Invoke-Command {
            [PSCustomObject]@{ Server = 'SRV01'; Drive = 'C:'; FreePercent = 12 }
            [PSCustomObject]@{ Server = 'SRV02'; Drive = 'C:'; FreePercent = 80 }
        }
        (Get-OpsDiskUsage -ComputerName SRV01, SRV02 -BelowPercent 20).Server | Should -Be 'SRV01'
    }

    It 'shows both permission layers of a share and marks a folder that is open to everyone' {
        $Folder = (New-Item "$TestDrive/HR" -ItemType Directory).FullName
        $Acl = New-Object System.Security.AccessControl.DirectorySecurity
        $Acl.SetAccessRuleProtection($true, $false)
        foreach ($Entry in @(@('S-1-5-32-544', 'FullControl'), @('S-1-1-0', 'Modify'))) {
            $Sid = New-Object System.Security.Principal.SecurityIdentifier $Entry[0]
            $Acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule $Sid, $Entry[1], 'ContainerInherit, ObjectInherit', 'None', 'Allow'))
        }
        Set-Acl -LiteralPath $Folder -AclObject $Acl
        # Runs the remote block here, against a real folder and a simulated share.
        Mock -ModuleName ServerOps Invoke-Command { & $ScriptBlock }
        Mock -ModuleName ServerOps Get-SmbShare { [PSCustomObject]@{ Name = 'HR'; Path = $Folder } }
        Mock -ModuleName ServerOps Get-SmbShareAccess {
            [PSCustomObject]@{ AccountName = 'Authenticated Users'; AccessControlType = 'Allow'; AccessRight = 'Change' }
        }
        $Result = Get-OpsShareAccess -ComputerName SRV01
        ($Result | Where-Object Layer -eq 'Share').Access | Should -Be 'Change'
        ($Result | Where-Object Layer -eq 'NTFS' | ForEach-Object { "$($_.Who)=$($_.Access)" } | Sort-Object) -join '; ' |
            Should -Be 'BUILTIN\Administrators=FullControl; Everyone=Modify'
        ($Result | Where-Object Note).Access | Should -Be 'Modify'
    }

    It 'restarts nothing with -WhatIf' {
        Mock -ModuleName ServerOps Restart-Computer { }
        Restart-OpsServer -ComputerName WEB01, WEB02 -WhatIf
        Should -Invoke -ModuleName ServerOps Restart-Computer -Times 0 -Exactly
    }

    Context 'after a restart' {
        BeforeEach {
            Mock -ModuleName ServerOps Restart-Computer { }
            Mock -ModuleName ServerOps Start-Sleep { }
            $global:OpsChecks = 0
        }
        AfterAll { Remove-Variable OpsChecks -Scope Global -ErrorAction SilentlyContinue }

        It 'waits for a service that starts late, instead of raising a false alarm' {
            Mock -ModuleName ServerOps Get-OpsServiceIssue {
                $global:OpsChecks++
                if ($global:OpsChecks -eq 2) { [PSCustomObject]@{ Service = 'MSDTC' } }     # 1 = before the restart
            }
            (Restart-OpsServer -ComputerName WEB02 -Confirm:$false).Result | Should -Be 'Healthy'
            $global:OpsChecks | Should -Be 3
        }

        It 'stops before the next server when a service stays down' {
            Mock -ModuleName ServerOps Get-OpsServiceIssue {
                $global:OpsChecks++
                if ($global:OpsChecks -gt 1) { [PSCustomObject]@{ Service = 'W3SVC' } }
            }
            { Restart-OpsServer -ComputerName WEB01, WEB02 -SettleMinutes 0 -Confirm:$false } | Should -Throw '*W3SVC*'
            Should -Invoke -ModuleName ServerOps Restart-Computer -Times 1 -Exactly
        }
    }
}
