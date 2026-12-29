function Get-OpsStaleComputer {
    <#
    .SYNOPSIS
        Computer accounts that have not signed in for a long time: candidates to disable. Changes nothing.
    .DESCRIPTION
        LastLogonDate can lag by up to about two weeks, so do not use a small number of days.
    .EXAMPLE
        Get-OpsStaleComputer -Days 90
    #>
    [CmdletBinding()]
    param([ValidateRange(30, 3650)][int]$Days = 90)

    $limit = (Get-Date).AddDays(-$Days)
    Get-ADComputer -Filter 'Enabled -eq $true' -Properties LastLogonDate, OperatingSystem, whenCreated |
        Where-Object { $_.whenCreated -lt $limit -and (-not $_.LastLogonDate -or $_.LastLogonDate -lt $limit) } |
        Sort-Object LastLogonDate | Select-Object Name, OperatingSystem, LastLogonDate, DistinguishedName
}
