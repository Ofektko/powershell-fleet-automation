function Get-OpsLockoutSource {
    <#
    .SYNOPSIS
        A user keeps getting locked out: from which computer?
    .DESCRIPTION
        Every lockout is recorded on the domain controller that holds the PDC Emulator role (event 4740).
    .EXAMPLE
        Get-OpsLockoutSource -UserName jdoe
    #>
    [CmdletBinding()]
    param(
        [string]$UserName,
        [int]$Hours = 24
    )
    Invoke-OpsCommand -ComputerName (Get-ADDomain).PDCEmulator -ArgumentList $Hours -ScriptBlock {
        param($Hours)
        $filter = @{ LogName = 'Security'; Id = 4740; StartTime = (Get-Date).AddHours(-$Hours) }
        Get-WinEvent -FilterHashtable $filter -ErrorAction SilentlyContinue | ForEach-Object {
            [PSCustomObject]@{ Time = $_.TimeCreated; User = $_.Properties[0].Value; CallerComputer = $_.Properties[1].Value }
        }
    } | Where-Object { -not $UserName -or $_.User -eq $UserName }
}
