function Get-OpsShare {
    <#
    .SYNOPSIS
        Shows the shared folders on every server.
    .EXAMPLE
        Get-OpsShare -ComputerName SRV01
    #>
    [CmdletBinding()]
    param([string[]]$ComputerName = (Get-OpsServer))

    Invoke-OpsCommand -ComputerName $ComputerName -ScriptBlock {
        Get-SmbShare | ForEach-Object {
            [PSCustomObject]@{
                Server = $env:COMPUTERNAME
                Share  = $_.Name
                Folder = $_.Path
                Note   = $_.Description
            }
        }
    }
}
