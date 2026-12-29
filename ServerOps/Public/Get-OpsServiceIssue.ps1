function Get-OpsServiceIssue {
    <#
    .SYNOPSIS
        Services that should run but do not. Skips trigger-start services, which stop by design.
    .EXAMPLE
        Get-OpsServiceIssue
    #>
    [CmdletBinding()]
    param([string[]]$ComputerName = (Get-OpsServer))

    Invoke-OpsCommand -ComputerName $ComputerName -ScriptBlock {
        Get-CimInstance Win32_Service -Filter "StartMode='Auto' AND State<>'Running'" |
            Where-Object { -not (Test-Path "HKLM:\SYSTEM\CurrentControlSet\Services\$($_.Name)\TriggerInfo") } |
            ForEach-Object {
                [PSCustomObject]@{
                    Server = $env:COMPUTERNAME; Service = $_.Name; DisplayName = $_.DisplayName
                    State = $_.State; ExitCode = $_.ExitCode; RunsAs = $_.StartName
                }
            }
    }
}
