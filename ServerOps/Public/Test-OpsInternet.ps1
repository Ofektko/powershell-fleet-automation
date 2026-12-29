function Test-OpsInternet {
    <#
    .SYNOPSIS
        "The server has no internet": is it the names (DNS) or the way out (gateway, NAT, firewall)?
    .DESCRIPTION
        NameWorks False and InternetByIP True points to DNS. Both False points to the way out.
    .EXAMPLE
        Test-OpsInternet -ComputerName SRV01, WEB01
    #>
    [CmdletBinding()]
    param(
        [string[]]$ComputerName = (Get-OpsServer),
        [string]$TestName = 'www.microsoft.com',
        [string]$TestAddress = '1.1.1.1'
    )
    Invoke-OpsCommand -ComputerName $ComputerName -ArgumentList $TestName, $TestAddress -ScriptBlock {
        param($name, $address)
        [PSCustomObject]@{
            Server       = $env:COMPUTERNAME
            Gateway      = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue).NextHop -join ', '
            NameWorks    = [bool](Resolve-DnsName $name -ErrorAction SilentlyContinue)
            InternetByIP = Test-NetConnection $address -Port 443 -InformationLevel Quiet -WarningAction SilentlyContinue
        }
    }
}
