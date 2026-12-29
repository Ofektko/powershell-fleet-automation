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

    It 'restarts nothing with -WhatIf' {
        Mock -ModuleName ServerOps Restart-Computer { }
        Restart-OpsServer -ComputerName WEB01, WEB02 -WhatIf
        Should -Invoke -ModuleName ServerOps Restart-Computer -Times 0 -Exactly
    }
}
