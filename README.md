# PowerShell Fleet Automation

[![PSScriptAnalyzer](https://github.com/Ofektko/powershell-fleet-automation/actions/workflows/lint.yml/badge.svg)](https://github.com/Ofektko/powershell-fleet-automation/actions/workflows/lint.yml)
[![Tests](https://github.com/Ofektko/powershell-fleet-automation/actions/workflows/tests.yml/badge.svg)](https://github.com/Ofektko/powershell-fleet-automation/actions/workflows/tests.yml)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%20%7C%207-5391FE?logo=powershell&logoColor=white)
![Windows Server](https://img.shields.io/badge/Windows_Server-2019%20%7C%202025-0078D6?logo=windows&logoColor=white)
![Active Directory](https://img.shields.io/badge/Active_Directory-0078D4?logo=microsoft&logoColor=white)

Agentless health auditing, on-demand remediation and a day-to-day toolkit for Windows servers, built on
**PowerShell remoting (WinRM)**.
Servers are discovered **dynamically from Active Directory**, so adding a server to the OU is all it takes to
bring it under management - no server lists to maintain.

Run against five Windows Server 2025 servers and two Windows 10/11 clients in a Hyper-V lab; the fan-out design is the
same for a larger OU.

---

## How it works

```mermaid
flowchart LR
    A[Admin host / DC] -->|Get-ADComputer<br/>OU=Servers| AD[(Active Directory)]
    AD -->|enabled servers| A
    A -->|Test-WSMan| F{Reachable?}
    F -->|no| W[Warning + skip]
    F -->|yes| P[Invoke-Command<br/>parallel fan-out]
    P --> S1[Server 1]
    P --> S2[Server 2]
    P --> SN[Server N]
    S1 & S2 & SN -->|PSCustomObject| R[Table + CSV report]
```

## Scripts

| Script | Type | What it does |
|---|---|---|
| [`Get-FleetComplianceAudit.ps1`](scripts/Get-FleetComplianceAudit.ps1) | Read-only | Uptime, free disk, RAM usage, **pending reboot** (CBS / Windows Update / file-rename), stopped or **missing** critical services, **clock skew** - exported to a timestamped CSV |
| [`Invoke-FleetRemediation.ps1`](scripts/Invoke-FleetRemediation.ps1) | Changes state | Cleans `C:\Windows\Temp` when free space drops below a threshold, restarts stopped critical services and **verifies** they came up. Supports `-WhatIf` |

## ServerOps toolkit

[`ServerOps`](ServerOps) is a PowerShell module with one small tool for each everyday question. By default a tool checks
every server in the OU, and a server that does not answer becomes a warning instead of stopping the others.

| The question | Tool | Lab status |
|---|---|---|
| Which tool do I need? | `Get-OpsTool` | Tested |
| Which servers do we manage? | `Get-OpsServer` | Tested |
| What do we have: version, memory, last boot, last patch, roles? | `Get-OpsInventory` | Tested |
| What is the address, gateway and DNS of every server? | `Get-OpsNetwork` | Tested |
| Is every server activated, and for how long? | `Get-OpsActivation` | Tested |
| How much disk space is left? | `Get-OpsDiskUsage` | Tested |
| Which files fill the disk? | `Find-OpsLargeFile` | Tested |
| Which services should run but do not? | `Get-OpsServiceIssue` | Tested |
| Which errors repeat? | `Get-OpsEventSummary` | Tested |
| Which updates are missing? | `Get-OpsPendingUpdate` | Tested |
| Who is a local administrator? | `Get-OpsLocalAdmin` | Tested |
| Which folders are shared? | `Get-OpsShare` | Tested |
| Who can open each shared folder? | `Get-OpsShareAccess` | Tested |
| Which computer accounts are no longer used? | `Get-OpsStaleComputer` | Tested |
| No answer: is it the name, the network or one service? | `Test-OpsPort` | Tested |
| No internet: is it DNS or the way out? | `Test-OpsInternet` | Tested |
| Which certificates expire soon? | `Get-OpsCertificateExpiry` | Ran, nothing to report |
| Where does a user keep getting locked out? | `Get-OpsLockoutSource` | Tested |
| Restart servers one at a time, and stop if one is unhealthy | `Restart-OpsServer` | Tested |

**Tested** means it returned real data from the lab servers. **Ran, nothing to report** means it finished without an error,
but the lab had no such case yet, so the result itself is not proven. Only `Restart-OpsServer` changes anything, and it asks first.

## Design decisions
- **Dynamic discovery** - targets come from an AD OU, not a hard-coded list.
- **WinRM reachability check** (`Test-WSMan`) instead of ping - ICMP is often blocked by the firewall even when remoting works.
- **Parallel execution** - one `Invoke-Command` call fans out to all hosts (`-ThrottleLimit 32`) instead of a serial loop.
- **Read vs. write separation** - the audit never changes anything; remediation is a separate script that follows PowerShell verb rules (`Get-` vs `Invoke-`) and supports `-WhatIf` / `-Confirm`.
- **Structured output** - every host returns a `PSCustomObject`, so results can be sorted, filtered or exported.
- **Remote errors are surfaced**, not swallowed - each failing host is reported by name.

---

## Usage

```powershell
# Read-only audit of the Servers OU plus the machine running the script
.\scripts\Get-FleetComplianceAudit.ps1 -SearchBase "OU=Servers,DC=lab,DC=local" -IncludeLocalHost

# The same audit for the Windows 10/11 clients
.\scripts\Get-FleetComplianceAudit.ps1 -SearchBase "OU=Workstations,DC=lab,DC=local"

# Dry run - show what would be remediated (servers OU + this host)
.\scripts\Invoke-FleetRemediation.ps1 -IncludeLocalHost -WhatIf

# Remediate, cleaning temp files when free space is below 20%
.\scripts\Invoke-FleetRemediation.ps1 -DiskThresholdPercent 20

# The toolkit: list the tools, ask all servers, or ask one
Import-Module .\ServerOps
Get-OpsTool
Get-OpsDiskUsage
Get-OpsDiskUsage -ComputerName SRV01
```

Built-in help: `Get-Help .\scripts\Get-FleetComplianceAudit.ps1 -Full`

### Requirements
- RSAT **ActiveDirectory** module on the admin host
- WinRM enabled on targets (`Enable-PSRemoting`, or via GPO in a domain)
- Local administrator rights on targets (remediation)

---

## Tests

[Pester](https://pester.dev) tests run on every pull request and every push to `main`, on Windows PowerShell 5.1 and on PowerShell 7.
Active Directory, WinRM and the servers are simulated, so no lab is needed. With Pester 5 installed:

```powershell
Invoke-Pester ./tests
```

They check the promises that matter most: `-WhatIf` starts no service and deletes no file, only files older than
3 days are removed, and a critical service that is **not installed** is reported. The audit used to skip such a
service in silence and show `None`, as if everything was fine. For ServerOps they check that every tool is exported and
documented, that `Restart-OpsServer -WhatIf` restarts nothing, and that it stops before the next server when one is unhealthy.

---

## Sample output

Lab run from `MGMT01` against all five servers ([raw CSV](samples/FleetAudit_five-servers.csv)):

| ComputerName | UptimeDays | FreePercentC | RAM_UsagePct | PendingReboot | RebootTriggers | StoppedServices | ClockSkewSec |
|---|---|---|---|---|---|---|---|
| MGMT01 | 1.4 | 59.1 | 79.2 | True | FileRename | None | -1 |
| WEB02 | 0.5 | 78.8 | 83.5 | False | None | None | 0 |
| SRV01 | 1.4 | 58.7 | 81.6 | False | None | None | 0 |
| WEB01 | 1.4 | 78.8 | 84.8 | False | None | None | 0 |
| SRV02 | 1.4 | 78.8 | 84.3 | False | None | None | 0 |

**Findings from the audit and the toolkit**
- `MGMT01` has a **pending reboot** caused by queued file-rename operations.
- RAM use looks high because Hyper-V Dynamic Memory gives each server only about what it needs.
- All five servers miss the **December 2026 security update** (`Get-OpsPendingUpdate`).
- `Get-OpsEventSummary` showed an unexpected shutdown on two servers at the same second. The Hyper-V host's own log confirmed
  that the **host** had gone down, so the servers were not the cause.
- The first `Restart-OpsServer` run called a healthy server broken: it checked after 60 seconds, before the
  **delayed-start services** were up. It now checks again for up to 5 minutes, and the second run ended as `Healthy`.

**An earlier run changed the design.** Two machines, `DC01` and a Windows 10 client named `SERVER1`, reported timestamps
10 hours apart ([raw CSV](samples/FleetAudit_lab-run.csv)). Each one stamped its own *local* time, so a wrong time zone and a real
clock problem looked the same. The audit now records **UTC** and computes real **clock skew**, the number that matters for
Kerberos (sign-in fails above 5 minutes).

---

## Managing Windows 10 and 11 clients

Windows Server has remote management on by default. Windows 10 and 11 do not, so one Group Policy, linked to
`OU=Workstations`, turns it on for every client:

| Setting | Value | Why |
|---|---|---|
| WinRM service | Automatic | It is running after every restart |
| Allow remote server management through WinRM | Enabled | The service listens for requests |
| Inbound firewall rule for port 5985 | Domain profile, only from `MGMT01` | No other machine can use it, and it stays closed on public networks |

**Checked before and after**

| Test | Before | After |
|---|---|---|
| `MGMT01` to `SERVER6` (Windows 10 Pro), port 5985 | Closed | **Open** |
| `MGMT01` to `SERVER8` (Windows 11 Pro), port 5985 | Closed | **Open** |
| `SRV01` to `SERVER6`, port 5985 | Not tested | **Blocked**, as intended |

The audit then found six computers in the OU. It returned results for the two that were on, with no pending reboot and no
stopped service, and named the other four in warnings instead of leaving them out in silence.

---

## File server with role-based access

`SRV01` holds a folder for each of two departments. Access follows **AGDLP**: a user goes into a global group by department,
that group goes into a domain local group by resource, and only the domain local group gets the permission.

```mermaid
flowchart LR
    U[dkatz] --> G[GG_HR<br/>who] --> D[DL_HR_Modify<br/>what it opens] -->|Modify| F[HR folder on SRV01]
```

The built-in `Users` group was removed from both folders, because every domain user is in it. `Get-OpsShareAccess` shows the
result for the HR share:

| Share | Layer | Who | Access |
|---|---|---|---|
| HR | Share | Authenticated Users | Change |
| HR | NTFS | CREATOR OWNER, SYSTEM, Administrators | Full control |
| HR | NTFS | `DL_HR_Modify` | Modify |

**Tested by signing in as a user of each department:** each one opened only the folder of their own department. With the share
permission lowered to Read, the HR user could no longer create a file although NTFS still allowed Modify: over the network, the
stricter of the two wins.

## Web servers

IIS was installed on `WEB01` and `WEB02` from `MGMT01` with one remote command. In an outage exercise the web service on
`WEB01` was stopped: `Test-OpsPort` showed port 80 closed on that server only, and `Get-OpsServiceIssue` named the stopped
service with exit code 0, meaning it was stopped and did not crash.

## Security baseline

Microsoft's Windows Server 2025 member server baseline was applied to `WEB01` only, with the **OSConfig** module and a Hyper-V
checkpoint as the way back. `WEB02` stays unchanged for comparison.

| Baseline settings on `WEB01` | Before | After |
|---|---|---|
| Compliant | 104 (30%) | **335 (98%)** |
| Not compliant | 239 | **8** |

After the restart the website still opened and `WEB01` was still managed from `MGMT01`.

**The 8 that remained were reviewed, not forced:**

| Settings | Finding | Result |
|---|---|---|
| Account lockout and minimum password length | The domain still had the default policy (no lockout, 7 characters), and domain account rules win over local ones | Fixed in the domain policy |
| Forced sign-out when logon hours end | Also set by the domain | Open |
| Names of the Administrator and Guest accounts | The baseline leaves the choice of names to the administrator | Open |
| Three user rights | Held by `IIS APPPOOL\DefaultAppPool`, the account that runs the website | Removed by OSConfig, see below |

**Compliance that improved by itself was a warning sign.** The next day the three IIS rights had become compliant although nobody
had changed them. Comparing the rights with the unchanged `WEB02` showed that they had been removed from the IIS account. OSConfig
**drift control** was on and enforces the baseline every 4 hours, which is the most likely cause. The website still worked after an
IIS restart, so the rights stay removed (least privilege). An application that does need such an exception must have it written
into the baseline, or it disappears again.

## Password policy and account lockout

| Who | Minimum length | Lockout | Where it is set |
|---|---|---|---|
| Everyone in the domain | 14 (was 7) | 3 attempts, 15 minutes (was none) | Default Domain Policy |
| Finance | 16 | 3 attempts, 15 minutes | Fine-Grained Password Policy on `GG_Finance` |

Checked with `Get-ADUserResultantPasswordPolicy`: a Finance user gets the stricter policy, and an HR user gets the domain default.
Then an account was locked on purpose: `Get-OpsLockoutSource` returned the time and the computer the wrong passwords came from,
and the account was unlocked.

---

## Lab environment

| Host | Role |
|---|---|
| `DC01` | Windows Server 2019 - AD DS, DNS, DHCP |
| `MGMT01` | Windows Server 2025 - management server; the scripts and the toolkit run from here |
| `SRV01` | Windows Server 2025 - file server |
| `WEB01`, `WEB02` | Windows Server 2025, Server Core (no desktop) - IIS web servers |
| `SRV02` | Windows Server 2025, Server Core - no role yet |
| `SERVER6`, `SERVER8` | Windows 10 Pro and Windows 11 Pro - managed clients |

The five Windows Server 2025 machines are in `OU=Servers`. The sample audit above ran before the roles were added.

See also: [ad-hyperv-enterprise-lab](https://github.com/ofektko/ad-hyperv-enterprise-lab).

## Roadmap
- Scheduled run via Task Scheduler with a gMSA
- HTML report and e-mail alerting on threshold breaches

---

**Author:** [Ofek Cohen](https://github.com/Ofektko) - IT Team Lead | Windows infrastructure, identity and endpoint management
