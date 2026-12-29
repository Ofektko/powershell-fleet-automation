function Get-OpsInventory {
    <#
    .SYNOPSIS
        What do we have? OS, build, CPU, memory, last boot, last patch and installed roles.
    .EXAMPLE
        Get-OpsInventory | Export-Csv inventory.csv -NoTypeInformation
    #>
    [CmdletBinding()]
    param([string[]]$ComputerName = (Get-OpsServer))

    Invoke-OpsCommand -ComputerName $ComputerName -ScriptBlock {
        $os  = Get-CimInstance Win32_OperatingSystem
        $cs  = Get-CimInstance Win32_ComputerSystem
        $fix = Get-HotFix | Where-Object InstalledOn | Sort-Object InstalledOn | Select-Object -Last 1
        [PSCustomObject]@{
            Server    = $env:COMPUTERNAME
            OS        = $os.Caption
            Build     = $os.BuildNumber
            CPUs      = $cs.NumberOfLogicalProcessors
            MemoryGB  = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
            LastBoot  = $os.LastBootUpTime
            LastPatch = $fix.InstalledOn
            Roles     = (Get-WindowsFeature | Where-Object { $_.Installed -and $_.FeatureType -eq 'Role' }).Name -join ', '
        }
    }
}
