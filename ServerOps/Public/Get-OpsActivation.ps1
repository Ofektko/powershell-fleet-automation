function Get-OpsActivation {
    <#
    .SYNOPSIS
        "Is every server activated?": Windows activation status and days left.
    .DESCRIPTION
        DaysLeft is empty when the activation has no time limit.
    .EXAMPLE
        Get-OpsActivation | Where-Object Status -ne 'Activated'
    #>
    [CmdletBinding()]
    param([string[]]$ComputerName = (Get-OpsServer))

    Invoke-OpsCommand -ComputerName $ComputerName -ScriptBlock {
        # The fixed ID selects Windows itself and skips other Microsoft products such as Office.
        $filter = "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL"
        Get-CimInstance SoftwareLicensingProduct -Filter $filter | ForEach-Object {
            $minutes = $_.GracePeriodRemaining
            [PSCustomObject]@{
                Server   = $env:COMPUTERNAME
                Edition  = $_.Name
                Status   = switch ($_.LicenseStatus) { 1 { 'Activated' } 5 { 'Notification' } 0 { 'Unlicensed' } default { 'Grace period' } }
                DaysLeft = if ($minutes) { [math]::Floor($minutes / 1440) }
            }
        }
    }
}
