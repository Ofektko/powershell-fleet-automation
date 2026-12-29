function Get-OpsEventSummary {
    <#
    .SYNOPSIS
        Critical and error events, grouped: what repeats, how often, and when it last happened.
    .EXAMPLE
        Get-OpsEventSummary -Hours 24 | Select-Object -First 10
    #>
    [CmdletBinding()]
    param(
        [string[]]$ComputerName = (Get-OpsServer),
        [int]$Hours = 24
    )
    Invoke-OpsCommand -ComputerName $ComputerName -ArgumentList $Hours -ScriptBlock {
        param($Hours)
        $filter = @{ LogName = 'System', 'Application'; Level = 1, 2; StartTime = (Get-Date).AddHours(-$Hours) }
        # Get-WinEvent sorts newest first, so the first event of each group is the latest one.
        Get-WinEvent -FilterHashtable $filter -ErrorAction SilentlyContinue |
            Group-Object ProviderName, Id | ForEach-Object {
                $last = $_.Group[0]
                [PSCustomObject]@{
                    Server = $env:COMPUTERNAME; Count = $_.Count; Source = $last.ProviderName; Id = $last.Id
                    LastSeen = $last.TimeCreated; Message = ("$($last.Message)" -split "`r?`n")[0]
                }
            }
    } | Sort-Object Count -Descending
}
