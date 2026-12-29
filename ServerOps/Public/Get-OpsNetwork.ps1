function Get-OpsNetwork {
    <#
    .SYNOPSIS
        "What is the address of every server?": IP address, gateway and DNS servers.
    .EXAMPLE
        Get-OpsNetwork | Format-Table
    #>
    [CmdletBinding()]
    param([string[]]$ComputerName = (Get-OpsServer))

    Invoke-OpsCommand -ComputerName $ComputerName -ScriptBlock {
        Get-NetIPConfiguration | Where-Object { $_.IPv4Address } | ForEach-Object {
            [PSCustomObject]@{
                Server    = $env:COMPUTERNAME
                IPAddress = $_.IPv4Address.IPAddress -join ', '
                Gateway   = $_.IPv4DefaultGateway.NextHop -join ', '
                Dns       = ($_.DNSServer | Where-Object AddressFamily -eq 2).ServerAddresses -join ', '
            }
        }
    }
}
