function Get-OpsServer {
    <#
    .SYNOPSIS
        Returns the names of the managed servers from Active Directory. The default target of every other tool.
    .EXAMPLE
        Get-OpsServer -IncludeDomainController
    #>
    [CmdletBinding()]
    param(
        [string]$SearchBase = "OU=Servers,$((Get-ADDomain).DistinguishedName)",
        [switch]$IncludeDomainController
    )
    Get-ADComputer -Filter 'Enabled -eq $true' -SearchBase $SearchBase | Select-Object -ExpandProperty DNSHostName
    if ($IncludeDomainController) { (Get-ADDomainController -Filter *).HostName }
}
