# AD Stale Account Report (free)

One PowerShell script that lists the Active Directory user and computer accounts nobody has used in X days. It only reads AD and changes nothing, so it is safe to run anywhere and safe to schedule.

**Read-only:** the script only uses `Get-ADDomain`, `Get-ADObject`, `Get-ADUser` and `Get-ADComputer`. It never disables, moves, deletes or edits an account.

## What it finds

- **Accounts that logged on before:** last logon older than `-DaysInactive` days (default 90).
- **Accounts that never logged on:** created more than `-DaysInactive` days ago. Brand-new accounts that haven't been used yet are not reported.

It always leaves out the built-in Administrator, Guest and krbtgt accounts, domain controllers, trust accounts, and disabled accounts (add `-IncludeDisabled` to see those).

Accounts with **PasswordNeverExpires** are counted and flagged in the log. They are often service accounts that don't sign in interactively, so check them before you touch them.

## Requirements

- Windows PowerShell 5.1 (built into Windows 10/11 and Windows Server 2016 and later)
- The ActiveDirectory module: already on a domain controller; on Windows 10/11 install **RSAT: Active Directory Domain Services and Lightweight Directory Tools** from Settings > Optional features
- Read access to AD (any domain user can normally read these attributes)

## Install

### From the PowerShell Gallery

```powershell
Install-Script -Name Get-AFStaleReport -Scope CurrentUser
```

Then run it by name: `Get-AFStaleReport.ps1`. (The first time, `Install-Script` may offer to add the scripts folder to your PATH.)

### Or download it

1. Download `Get-AFStaleReport.ps1` from this repository to a folder, for example `C:\Scripts\StaleReport`.
2. Unblock it once: `Unblock-File C:\Scripts\StaleReport\Get-AFStaleReport.ps1`
3. If your execution policy blocks scripts, allow them for this window only: `Set-ExecutionPolicy -Scope Process Bypass`

## Usage

```powershell
# Whole domain, users and computers, 90 days
.\Get-AFStaleReport.ps1

# Workstations only, 60 days
.\Get-AFStaleReport.ps1 -AccountType Computer -DaysInactive 60 -SearchBase "OU=Workstations,DC=contoso,DC=com"

# Users only, and show the ones whose password never expires
.\Get-AFStaleReport.ps1 -AccountType User -PassThru | Where-Object PasswordNeverExpires
```

| Parameter | What it does |
|---|---|
| `-AccountType` | `User`, `Computer` or `Both` (default). |
| `-DaysInactive` | Days without a logon that make an account stale. Default 90. |
| `-SearchBase` | One or more OU distinguished names to search. Defaults to the whole domain. |
| `-IncludeDisabled` | Also list accounts that are already disabled. |
| `-PassThru` | Also output the rows as objects, for piping. |
| `-LogDirectory` | Where the log, CSV and HTML report go. Defaults to `logs` next to the script. |

The results show on screen and are saved to `logs\stale-report-<time>.csv`, plus an **HTML report** (`.html`, open it in any browser: a summary followed by every account) and a `.log`. The CSV has the account type, name, enabled state, last logon, days since logon, creation date, password last set, PasswordNeverExpires, operating system (computers), description, the reason it was listed, and the distinguished name.

Built-in help: `Get-Help .\Get-AFStaleReport.ps1 -Full`

### About accuracy (please read)

The script uses `lastLogonTimestamp`. Every domain controller shares it, so one query covers the whole domain, but it is **not** updated at every sign-in. A domain controller only writes a new value when the stored one is older than the sync interval (`msDS-LogonTimeSyncInterval`, 14 days by default), so in practice the value can be about 9 to 14 days behind the real last sign-in. Some background authentication (for example Kerberos S4U on behalf of a user) can also update it without the person actually signing in.

What that means for you:

- Use a threshold well above 14 days (60 or 90 is typical). With that, the lag doesn't change who ends up on the list.
- Treat the list as **candidates**, not a verdict. Before you disable anything, check a second signal (the account owner, HR, the last password change, whether it runs a service) and remember people on leave.

Microsoft's write-up: [Last-Logon-Timestamp attribute](https://learn.microsoft.com/windows/win32/adschema/a-lastlogontimestamp).

## Running it on a schedule

A monthly Task Scheduler job:

```
Program: powershell.exe
Arguments: -NoProfile -ExecutionPolicy Bypass -File "C:\Scripts\StaleReport\Get-AFStaleReport.ps1"
```

## More from AdminForge Labs

**Next step:** the [AD Account & Password Audit kit](https://adminforgelabs.gumroad.com/l/xnpck) ($19) adds old and never-expiring passwords and disabled accounts still in groups. Or get 3 kits for $49: https://adminforgelabs.gumroad.com/l/wbxcjx

Paid PowerShell kits for Active Directory admins, each tested on a lab domain, with a README and logging:

- **[AD User Onboarding & Offboarding Kit](https://adminforgelabs.gumroad.com/l/ad-onboarding-kit)** ($24): joiners and leavers as one tested command each, with `-WhatIf` previews. Stale accounts usually pile up because offboarding depends on someone remembering every step.
- **[AD Backup & Recovery Readiness](https://adminforgelabs.gumroad.com/l/jfmoaj)** ($29): one read-only script that answers "if a domain controller died tonight, could you get AD back?" It checks backup age per partition, tombstone lifetime, AD Recycle Bin, FSMO role holders and the DSRM password reminder, and comes with a recovery runbook.

All tools: https://adminforgelabs.gumroad.com

This free report on Gumroad: https://adminforgelabs.gumroad.com/l/xpjaw

## License

MIT. See [LICENSE.txt](LICENSE.txt). Provided as is: test in a non-production environment first.
