function Get-OpsPendingUpdate {
    <#
    .SYNOPSIS
        Updates each server still needs. Only searches: Windows does not allow installing over a remote session.
    .DESCRIPTION
        MaxSizeMB is the upper limit Windows reports. The real download is usually much smaller.
    .EXAMPLE
        Get-OpsPendingUpdate -ComputerName WEB01
    #>
    [CmdletBinding()]
    param([string[]]$ComputerName = (Get-OpsServer))

    Invoke-OpsCommand -ComputerName $ComputerName -ScriptBlock {
        $searcher = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()
        foreach ($update in $searcher.Search('IsInstalled=0 AND IsHidden=0').Updates) {
            [PSCustomObject]@{
                Server = $env:COMPUTERNAME; Severity = $update.MsrcSeverity; Title = $update.Title
                MaxSizeMB = [math]::Round($update.MaxDownloadSize / 1MB)
            }
        }
    }
}
