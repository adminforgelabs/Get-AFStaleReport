# Changelog

## 1.0.1 - unreleased
- 2026-12-12: text only, no code changes. The help and README no longer point to a Cleanup
  kit that is not on sale; they point to the AD Account & Password Audit kit ($19) and the
  3-kit bundle ($49). Gallery tags added: Inactive, Cleanup, LastLogon, Users, Computers,
  PSEdition_Core (lab run passed 16/16 in PowerShell 7 and in Windows PowerShell 5.1).

## 1.0.0 - unreleased
- 2026-12-11: PowerShell Gallery / GitHub package. Same code as the free Gumroad version
  (free-tools/ad-stale-report, QA-approved); only the PSScriptInfo block changed: tags
  ActiveDirectory AD Stale Accounts Audit Report PSEdition_Desktop, ProjectUri
  https://adminforgelabs.gumroad.com/l/xpjaw, longer release notes. README adds
  Install-Script instructions and links to the paid kits.
- 2026-12-07: PowerShell Gallery metadata (PSScriptInfo), help and README explain the
  lastLogonTimestamp lag. Scan logic unchanged.
- 2026-12-06: HTML report next to the CSV; CSV is UTF-8.
- First version: read-only report of stale user and computer accounts (lastLogonTimestamp),
  with -AccountType, -DaysInactive, -SearchBase, -IncludeDisabled, -PassThru and -LogDirectory.
