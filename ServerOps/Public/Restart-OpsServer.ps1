function Restart-OpsServer {
    <#
    .SYNOPSIS
        Restarts servers ONE AT A TIME, waits for each, and stops if one does not come back healthy.
    .DESCRIPTION
        Healthy = answers over PowerShell remoting, and no automatic service is down that was running before.
        Some automatic services start late on purpose (Delayed Start), so the check repeats for up to SettleMinutes.
    .EXAMPLE
        Restart-OpsServer -ComputerName WEB01, WEB02 -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)][string[]]$ComputerName,
        [int]$TimeoutMinutes = 15,
        [int]$SettleMinutes = 5
    )
    foreach ($computer in $ComputerName) {
        if (-not $PSCmdlet.ShouldProcess($computer, 'Restart and wait')) { continue }

        $before  = @(Get-OpsServiceIssue -ComputerName $computer -WarningAction Stop)
        $restart = @{ ComputerName = $computer; Force = $true; Wait = $true; For = 'PowerShell'; Timeout = $TimeoutMinutes * 60; ErrorAction = 'Stop' }
        # Windows PowerShell 5.1 uses DCOM by default, which server firewalls often block. WSMan is WinRM.
        if ($PSVersionTable.PSEdition -ne 'Core') { $restart.Protocol = 'WSMan' }
        Restart-Computer @restart -Confirm:$false

        $deadline = (Get-Date).AddMinutes($SettleMinutes)
        do {
            Start-Sleep -Seconds 15
            try {
                $broken = @(Get-OpsServiceIssue -ComputerName $computer -WarningAction Stop |
                    Where-Object Service -notin $before.Service | ForEach-Object Service)
            }
            catch { $broken = @('PowerShell remoting') }
        } while ($broken -and (Get-Date) -lt $deadline)
        if ($broken) { throw "$computer is back, but still down after $SettleMinutes minutes: $($broken -join ', '). Stopping here." }
        [PSCustomObject]@{ Server = $computer; Result = 'Healthy'; Finished = Get-Date }
    }
}
