@{
    RootModule        = 'ServerOps.psm1'
    ModuleVersion     = '0.1.0'
    GUID              = '751e46c9-1da1-4530-a580-e2d7d3b59c00'
    Author            = 'Ofek Cohen'
    Description       = 'Day-to-day tools for managing Windows servers over PowerShell remoting.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('Get-OpsServer', 'Get-OpsInventory', 'Get-OpsDiskUsage', 'Find-OpsLargeFile', 'Get-OpsServiceIssue',
        'Get-OpsEventSummary', 'Get-OpsPendingUpdate', 'Get-OpsLocalAdmin', 'Get-OpsCertificateExpiry',
        'Get-OpsLockoutSource', 'Get-OpsStaleComputer', 'Test-OpsPort', 'Restart-OpsServer', 'Get-OpsShare', 'Get-OpsShareAccess',
        'Get-OpsNetwork', 'Test-OpsInternet', 'Get-OpsActivation', 'Get-OpsTool')
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
