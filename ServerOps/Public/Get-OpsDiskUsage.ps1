function Get-OpsDiskUsage {
    <#
    .SYNOPSIS
        Free space on every local disk of every server. Low disks come first.
    .EXAMPLE
        Get-OpsDiskUsage -BelowPercent 20
    #>
    [CmdletBinding()]
    param(
        [string[]]$ComputerName = (Get-OpsServer),
        [ValidateRange(1, 100)][int]$BelowPercent = 100
    )
    Invoke-OpsCommand -ComputerName $ComputerName -ScriptBlock {
        Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3 AND Size>0' | ForEach-Object {
            [PSCustomObject]@{
                Server      = $env:COMPUTERNAME
                Drive       = $_.DeviceID
                SizeGB      = [math]::Round($_.Size / 1GB, 1)
                FreeGB      = [math]::Round($_.FreeSpace / 1GB, 1)
                FreePercent = [math]::Round($_.FreeSpace / $_.Size * 100, 1)
            }
        }
    } | Where-Object FreePercent -le $BelowPercent | Sort-Object FreePercent
}
