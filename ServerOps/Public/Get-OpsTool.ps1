function Get-OpsTool {
    <#
    .SYNOPSIS
        "Which tool do I need?": lists every tool in this toolkit with one line about it.
    .EXAMPLE
        Get-OpsTool
    .EXAMPLE
        Get-OpsTool disk
    #>
    [CmdletBinding()]
    param([string]$Word = '')

    # Only the exported tools. The internal helper functions stay out of the list.
    (Get-Module ServerOps).ExportedFunctions.Keys | Sort-Object | ForEach-Object {
        [PSCustomObject]@{ Tool = $_; WhatItDoes = (Get-Help $_).Synopsis.Trim() }
    } | Where-Object { "$($_.Tool) $($_.WhatItDoes)" -like "*$Word*" }
}
