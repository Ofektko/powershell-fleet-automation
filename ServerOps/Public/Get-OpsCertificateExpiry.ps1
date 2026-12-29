function Get-OpsCertificateExpiry {
    <#
    .SYNOPSIS
        Computer certificates that expire soon. An expired certificate is a common, avoidable outage.
    .EXAMPLE
        Get-OpsCertificateExpiry -Days 60
    #>
    [CmdletBinding()]
    param(
        [string[]]$ComputerName = (Get-OpsServer),
        [int]$Days = 30
    )
    Invoke-OpsCommand -ComputerName $ComputerName -ArgumentList $Days -ScriptBlock {
        param($Days)
        Get-ChildItem Cert:\LocalMachine\My | Where-Object NotAfter -lt (Get-Date).AddDays($Days) | ForEach-Object {
            [PSCustomObject]@{
                Server = $env:COMPUTERNAME; Subject = $_.Subject; Expires = $_.NotAfter
                DaysLeft = [math]::Floor(($_.NotAfter - (Get-Date)).TotalDays); Issuer = $_.Issuer
            }
        }
    } | Sort-Object DaysLeft
}
