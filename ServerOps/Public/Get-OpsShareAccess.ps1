function Get-OpsShareAccess {
    <#
    .SYNOPSIS
        Who can open each shared folder? Shows the share permission and the NTFS permission one under the other.
    .DESCRIPTION
        A user coming over the network must pass both lists, and the stricter one wins.
        The Note column marks an NTFS permission that is open to every user, a common audit finding.
    .EXAMPLE
        Get-OpsShareAccess -ComputerName SRV01 | Format-Table
    .EXAMPLE
        Get-OpsShareAccess | Where-Object Note
    #>
    [CmdletBinding()]
    param([string[]]$ComputerName = (Get-OpsServer))

    Invoke-OpsCommand -ComputerName $ComputerName -ScriptBlock {
        # Windows stores some rights as a raw number. These are the three common ones.
        $RawRights = @{ '268435456' = 'FullControl'; '-536805376' = 'Modify'; '-1610612736' = 'ReadAndExecute' }
        # Everyone, Authenticated Users, Users and Domain Users, by SID because names change with the Windows language.
        $Broad = '^(S-1-1-0|S-1-5-11|S-1-5-32-545|S-1-5-21-.+-513)$'

        # Special shares (C$, ADMIN$, IPC$) are for administrators only, so they are left out.
        foreach ($Share in Get-SmbShare -Special $false | Where-Object Path) {
            foreach ($Rule in Get-SmbShareAccess -Name $Share.Name) {
                [PSCustomObject]@{
                    Server = $env:COMPUTERNAME; Share = $Share.Name; Layer = 'Share'; Who = $Rule.AccountName
                    Type = "$($Rule.AccessControlType)"; Access = "$($Rule.AccessRight)"; Note = ''
                }
            }
            $Rules = (Get-Acl -LiteralPath $Share.Path).GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier])
            foreach ($Rule in $Rules) {
                $Sid = $Rule.IdentityReference
                $Name = try { $Sid.Translate([System.Security.Principal.NTAccount]).Value } catch { "$Sid (name not found)" }
                $Access = "$($Rule.FileSystemRights)" -replace ', Synchronize$'
                if ($RawRights.ContainsKey($Access)) { $Access = $RawRights[$Access] }
                [PSCustomObject]@{
                    Server = $env:COMPUTERNAME; Share = $Share.Name; Layer = 'NTFS'; Who = $Name
                    Type = "$($Rule.AccessControlType)"; Access = $Access
                    Note = if ("$($Rule.AccessControlType)" -eq 'Allow' -and $Sid.Value -match $Broad) { 'Open to every user' } else { '' }
                }
            }
        }
    }
}
