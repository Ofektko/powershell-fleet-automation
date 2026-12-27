# PowerShell Fleet Automation

[![PSScriptAnalyzer](https://github.com/Ofektko/powershell-fleet-automation/actions/workflows/lint.yml/badge.svg)](https://github.com/Ofektko/powershell-fleet-automation/actions/workflows/lint.yml)
[![Tests](https://github.com/Ofektko/powershell-fleet-automation/actions/workflows/tests.yml/badge.svg)](https://github.com/Ofektko/powershell-fleet-automation/actions/workflows/tests.yml)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%20%7C%207-5391FE?logo=powershell&logoColor=white)
![Windows Server](https://img.shields.io/badge/Windows_Server-2019-0078D6?logo=windows&logoColor=white)
![Active Directory](https://img.shields.io/badge/Active_Directory-0078D4?logo=microsoft&logoColor=white)

Agentless health auditing and on-demand remediation for Windows servers, built on **PowerShell remoting (WinRM)**.
Servers are discovered **dynamically from Active Directory**, so adding a server to the OU is all it takes to
bring it under management - no server lists to maintain.

Tested in a two-server Hyper-V lab; the fan-out design is the same for a larger OU.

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

### Design decisions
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

# Dry run - show what would be remediated (servers OU + this host)
.\scripts\Invoke-FleetRemediation.ps1 -IncludeLocalHost -WhatIf

# Remediate, cleaning temp files when free space is below 20%
.\scripts\Invoke-FleetRemediation.ps1 -DiskThresholdPercent 20
```

Built-in help: `Get-Help .\scripts\Get-FleetComplianceAudit.ps1 -Full`

### Requirements
- RSAT **ActiveDirectory** module on the admin host
- WinRM enabled on targets (`Enable-PSRemoting`, or via GPO in a domain)
- Local administrator rights on targets (remediation)

---

## Tests

14 [Pester](https://pester.dev) tests run on every push, on Windows PowerShell 5.1 and on PowerShell 7.
Active Directory, WinRM and the servers are simulated, so no lab is needed. With Pester 5 installed:

```powershell
Invoke-Pester ./tests
```

They check the promises that matter most: `-WhatIf` starts no service and deletes no file, only files older than
3 days are removed, and a critical service that is **not installed** is reported. The audit used to skip such a
service in silence and show `None`, as if everything was fine.

---

## Sample output

Lab run against the domain controller and a member server ([raw CSV](samples/FleetAudit_lab-run.csv)). It predates the
`ClockSkewSec` column, which was added because of what this run showed:

| ComputerName | UptimeDays | FreePercentC | RAM_UsagePct | PendingReboot | RebootTriggers | StoppedServices |
|---|---|---|---|---|---|---|
| DC01 | 0 | 17.2 | 34.1 | True | FileRename | None |
| SERVER1 | 0 | 85.6 | 26.2 | False | None | None |

**Findings from this run**
- `DC01` had a **pending reboot** caused by queued file-rename operations, and only 17% free space on C: - close to the remediation threshold.
- The two hosts reported timestamps **10 hours apart**. Each host stamped its own *local* time, so a
  time-zone mismatch on the new VM and a real clock problem looked the same. The audit now records time in **UTC** and computes real
  **clock skew** against the auditing host - the number that matters for Kerberos (fails above 5 minutes).

---

## Lab environment

| Host | Role |
|---|---|
| `DC01` | Windows Server 2019 - AD DS, DNS, DHCP; admin host for the scripts |
| `SERVER1` | Member server in `OU=Servers` |

See also: [ad-hyperv-enterprise-lab](https://github.com/ofektko/ad-hyperv-enterprise-lab).

## Roadmap
- Scheduled run via Task Scheduler with a gMSA
- HTML report and e-mail alerting on threshold breaches

---

**Author:** [Ofek Cohen](https://github.com/Ofektko) - IT Team Lead | Windows infrastructure, identity and endpoint management
