function Get-OpsLocalAdmin {
    <#
    .SYNOPSIS
        Who is a local administrator on each server? A basic question in every security audit.
    .EXAMPLE
        Get-OpsLocalAdmin | Where-Object Type -eq 'User'
    #>
    [CmdletBinding()]
    param([string[]]$ComputerName = (Get-OpsServer))

    Invoke-OpsCommand -ComputerName $ComputerName -ScriptBlock {
        # The SID is the same in every Windows language. The group name is not.
        Get-LocalGroupMember -SID 'S-1-5-32-544' | ForEach-Object {
            [PSCustomObject]@{
                Server = $env:COMPUTERNAME; Member = $_.Name
                Type = "$($_.ObjectClass)"; Source = "$($_.PrincipalSource)"
            }
        }
    }
}
