function Invoke-OpsCommand {
    # Runs a block on many servers at once. A server that fails becomes a warning and never stops the others.
    param(
        [string[]]$ComputerName,
        [scriptblock]$ScriptBlock,
        [object[]]$ArgumentList
    )
    $remote = @{ ComputerName = $ComputerName; ScriptBlock = $ScriptBlock; ErrorAction = 'SilentlyContinue'; ErrorVariable = 'failed' }
    if ($ArgumentList) { $remote.ArgumentList = $ArgumentList }

    Invoke-Command @remote | Select-Object * -ExcludeProperty PSComputerName, RunspaceId, PSShowComputerName
    foreach ($problem in $failed) { Write-Warning "$($problem.TargetObject): $($problem.Exception.Message)" }
}
