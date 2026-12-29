function Find-OpsLargeFile {
    <#
    .SYNOPSIS
        The disk is full: which files take the space? Read-only.
    .EXAMPLE
        Find-OpsLargeFile -ComputerName SRV01 -Path D:\ -Top 10
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ComputerName,
        [string]$Path = 'C:\',
        [int]$Top = 20
    )
    Invoke-OpsCommand -ComputerName $ComputerName -ArgumentList $Path, $Top -ScriptBlock {
        param($Path, $Top)
        Get-ChildItem -LiteralPath $Path -Recurse -File -Force -ErrorAction SilentlyContinue |
            Sort-Object Length -Descending | Select-Object -First $Top |
            Select-Object @{ n = 'SizeMB'; e = { [math]::Round($_.Length / 1MB) } }, LastWriteTime, FullName
    }
}
