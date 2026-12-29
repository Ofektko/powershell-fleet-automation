function Test-OpsPort {
    <#
    .SYNOPSIS
        "The server does not respond": is it name resolution, the network, or one service?
    .EXAMPLE
        Test-OpsPort -ComputerName WEB01, WEB02 -Port 80, 5985
    #>
    [CmdletBinding()]
    param(
        [string[]]$ComputerName = (Get-OpsServer),
        [int[]]$Port = @(5985, 445, 3389)
    )
    foreach ($computer in $ComputerName) {
        $dns = Resolve-DnsName -Name $computer -Type A -ErrorAction SilentlyContinue
        foreach ($p in $Port) {
            [PSCustomObject]@{
                Server = $computer; DnsOk = [bool]$dns; Port = $p
                Open   = [bool]$dns -and (Test-NetConnection $computer -Port $p -InformationLevel Quiet -WarningAction SilentlyContinue)
            }
        }
    }
}
