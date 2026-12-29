# Loads every tool. One function per file, so each tool can be read, tested and reviewed on its own.
Get-ChildItem "$PSScriptRoot\Private\*.ps1", "$PSScriptRoot\Public\*.ps1" | ForEach-Object { . $_.FullName }
