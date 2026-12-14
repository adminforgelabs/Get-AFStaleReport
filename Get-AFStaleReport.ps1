<#PSScriptInfo

.VERSION 1.0.1

.GUID 4defe913-1be1-4ff2-8c38-3af534d17416

.AUTHOR AdminForge Labs

.COMPANYNAME AdminForge Labs

.COPYRIGHT (c) 2026 AdminForge Labs. MIT License.

.TAGS ActiveDirectory AD Stale Accounts Audit Report Inactive Cleanup LastLogon Users Computers PSEdition_Desktop PSEdition_Core

.LICENSEURI https://opensource.org/license/mit

.PROJECTURI https://adminforgelabs.gumroad.com/l/xpjaw

.ICONURI

.EXTERNALMODULEDEPENDENCIES

.REQUIREDSCRIPTS

.EXTERNALSCRIPTDEPENDENCIES

.RELEASENOTES
1.0.1: text only, no code changes. Next step: the AD Account & Password Audit kit ($19, https://adminforgelabs.gumroad.com/l/xnpck) adds old and never-expiring passwords and disabled accounts still in groups. Or get 3 kits for $49: https://adminforgelabs.gumroad.com/l/wbxcjx. More search tags.
1.0.0: first public version. Read-only report of stale AD user and computer accounts (lastLogonTimestamp), CSV + HTML report + log. Changes nothing in Active Directory. Needs Windows PowerShell 5.1 and the ActiveDirectory module (RSAT).

.PRIVATEDATA

#>

<#
.SYNOPSIS
    Lists user and computer accounts that nobody has used for a set number of days.

.DESCRIPTION
    Reports accounts whose last logon is older than -DaysInactive (default 90), and
    accounts that have never logged on and were created more than -DaysInactive days ago.
    New accounts that simply have not been used yet are not reported.

    This script only reads Active Directory. It changes nothing.

    Results are saved as a CSV (for Excel) and an HTML report you can open in any
    browser and hand to a manager or auditor.

    Always left out:
      - critical system objects (built-in Administrator, Guest, krbtgt, domain controllers)
      - trust accounts and domain controller computer accounts
      - disabled accounts, unless you add -IncludeDisabled

    The last logon comes from lastLogonTimestamp, which every domain controller shares
    but which is only updated when the stored value is older than about 9 to 14 days
    (msDS-LogonTimeSyncInterval, default 14). So it can be up to 14 days behind. With a
    60 or 90 day threshold that is fine for finding cleanup candidates, but check more
    than one signal before you disable anything.

    This is the free report from AdminForge Labs.
    Next step: the AD Account & Password Audit kit ($19, https://adminforgelabs.gumroad.com/l/xnpck)
    adds old and never-expiring passwords and disabled accounts still in groups.
    Or get 3 kits for $49: https://adminforgelabs.gumroad.com/l/wbxcjx
    More tools: https://adminforgelabs.gumroad.com

.PARAMETER AccountType
    User, Computer or Both. Default Both.

.PARAMETER DaysInactive
    How many days without a logon makes an account stale. Default 90.

.PARAMETER SearchBase
    Distinguished names of one or more OUs to search. Defaults to the whole domain.

.PARAMETER IncludeDisabled
    Also reports accounts that are already disabled.

.PARAMETER PassThru
    Also outputs the report rows as objects, for piping.

.PARAMETER LogDirectory
    Folder for the log, CSV and HTML report. Defaults to a "logs" folder next to this script.

.EXAMPLE
    .\Get-AFStaleReport.ps1
    Reports users and computers with no logon in 90 days, across the domain.

.EXAMPLE
    .\Get-AFStaleReport.ps1 -AccountType Computer -DaysInactive 60 -SearchBase "OU=Workstations,DC=contoso,DC=com"

.EXAMPLE
    .\Get-AFStaleReport.ps1 -AccountType User -PassThru | Where-Object PasswordNeverExpires

.NOTES
    AdminForge Labs - AD Stale Account Report (free)
    Requires Windows PowerShell 5.1 and the ActiveDirectory module (RSAT).
    MIT License. See LICENSE.txt.
#>
[CmdletBinding()]
param(
    [ValidateSet('User', 'Computer', 'Both')]
    [string]$AccountType = 'Both',

    [ValidateRange(1, 3650)]
    [int]$DaysInactive = 90,

    [string[]]$SearchBase,

    [switch]$IncludeDisabled,

    [switch]$PassThru,

    [string]$LogDirectory = (Join-Path -Path $PSScriptRoot -ChildPath 'logs')
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

if (-not (Test-Path -LiteralPath $LogDirectory)) {
    New-Item -ItemType Directory -Path $LogDirectory -Force | Out-Null
}
$stamp      = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$logFile    = Join-Path $LogDirectory "stale-report-$stamp.log"
$reportFile = Join-Path $LogDirectory "stale-report-$stamp.csv"

function Write-AFLog {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Coloured console status lines on purpose; every line is also written to the log file.')]
    param([string]$Message, [ValidateSet('INFO','WARN','ERROR')][string]$Level = 'INFO')
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    Add-Content -LiteralPath $logFile -Value $line
    switch ($Level) {
        'ERROR' { Write-Host $line -ForegroundColor Red }
        'WARN'  { Write-Host $line -ForegroundColor Yellow }
        default { Write-Host $line }
    }
}

function ConvertFrom-FileTimeSafe {
    param($Value)
    if ($null -eq $Value) { return $null }
    $ft = [int64]$Value
    if ($ft -le 0 -or $ft -eq [int64]::MaxValue) { return $null }
    return [datetime]::FromFileTime($ft)
}

$domain = Get-ADDomain
if (-not $SearchBase) { $SearchBase = @($domain.DistinguishedName) }
foreach ($base in $SearchBase) {
    try { Get-ADObject -Identity $base | Out-Null }
    catch { throw "-SearchBase '$base' was not found in Active Directory ($($_.Exception.Message)). Check the distinguished name. Nothing was reported." }
}

$now    = Get-Date
$cutoff = $now.AddDays(-$DaysInactive)

Write-AFLog -Message "Stale account report by $env:USERDOMAIN\$env:USERNAME. Type: $AccountType. Inactive: $DaysInactive days (before $($cutoff.ToString('yyyy-MM-dd HH:mm')))."
Write-AFLog -Message "Search base: $($SearchBase -join '; ')"

# ---- Collect candidates ----
$props   = @('lastLogonTimestamp', 'whenCreated', 'pwdLastSet', 'Description', 'Enabled',
             'isCriticalSystemObject', 'PasswordNeverExpires', 'userAccountControl', 'primaryGroupID')
$objects = New-Object System.Collections.Generic.List[object]
foreach ($base in $SearchBase) {
    if ($AccountType -in 'User', 'Both') {
        foreach ($u in @(Get-ADUser -Filter * -SearchBase $base -Properties $props)) {
            $u | Add-Member -NotePropertyName AFType -NotePropertyValue 'User' -Force
            $objects.Add($u)
        }
    }
    if ($AccountType -in 'Computer', 'Both') {
        foreach ($c in @(Get-ADComputer -Filter * -SearchBase $base -Properties ($props + 'OperatingSystem'))) {
            $c | Add-Member -NotePropertyName AFType -NotePropertyValue 'Computer' -Force
            $objects.Add($c)
        }
    }
}

# Overlapping search bases can return the same object twice.
$seen   = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
$report = New-Object System.Collections.Generic.List[object]

foreach ($o in $objects) {
    if (-not $seen.Add($o.DistinguishedName)) { continue }

    # Never report the domain's own critical accounts.
    if ($o.isCriticalSystemObject) { continue }
    if ($o.primaryGroupID -in 516, 521) { continue }                  # domain controllers / RODCs
    if ($o.AFType -eq 'User' -and ([int]$o.userAccountControl -band 2048)) { continue }  # trust accounts
    if (-not $IncludeDisabled -and -not $o.Enabled) { continue }

    $lastLogon = ConvertFrom-FileTimeSafe $o.lastLogonTimestamp
    $created   = $o.whenCreated

    $isStale = if ($lastLogon) { $lastLogon -lt $cutoff } else { $created -lt $cutoff }
    if (-not $isStale) { continue }

    if ($lastLogon) { $reason = "No logon for $([int]($now - $lastLogon).TotalDays) days" }
    else { $reason = "Never logged on; created $([int]($now - $created).TotalDays) days ago" }

    $pwdSet = ConvertFrom-FileTimeSafe $o.pwdLastSet

    $report.Add([pscustomobject]@{
        AccountType          = $o.AFType
        SamAccountName       = $o.SamAccountName
        Name                 = $o.Name
        Enabled              = $o.Enabled
        LastLogon            = if ($lastLogon) { $lastLogon.ToString('yyyy-MM-dd HH:mm') } else { 'Never' }
        DaysSinceLogon       = if ($lastLogon) { [int]($now - $lastLogon).TotalDays } else { '' }
        WhenCreated          = $created.ToString('yyyy-MM-dd')
        PasswordLastSet      = if ($pwdSet) { $pwdSet.ToString('yyyy-MM-dd') } else { 'Never' }
        PasswordNeverExpires = $o.PasswordNeverExpires
        OperatingSystem      = if ($o.AFType -eq 'Computer') { $o.OperatingSystem } else { '' }
        Description          = $o.Description
        Reason               = $reason
        DistinguishedName    = $o.DistinguishedName
    })
}

$sorted = @($report | Sort-Object AccountType, @{ Expression = { if ($_.DaysSinceLogon -eq '') { [int]::MaxValue } else { [int]$_.DaysSinceLogon } }; Descending = $true })
if ($sorted.Count -gt 0) {
    $sorted | Format-Table AccountType, SamAccountName, Enabled, LastLogon, WhenCreated, Reason -AutoSize | Out-Host
}
# UTF-8 so names with accents survive (Windows PowerShell 5.1 defaults to ASCII).
$sorted | Export-Csv -LiteralPath $reportFile -NoTypeInformation -Encoding UTF8

$userCount     = @($sorted | Where-Object AccountType -eq 'User').Count
$computerCount = @($sorted | Where-Object AccountType -eq 'Computer').Count
$neverExpire   = @($sorted | Where-Object PasswordNeverExpires).Count
Write-AFLog -Message "$($sorted.Count) stale account(s): $userCount user(s), $computerCount computer(s)."
if ($neverExpire -gt 0) {
    Write-AFLog -Message "$neverExpire stale account(s) have a password that never expires. These are often service accounts: check them before disabling." -Level 'WARN'
}

# ---- HTML report (open in any browser; easy to hand to a manager or auditor) ----
$htmlFile = Join-Path $LogDirectory "stale-report-$stamp.html"
function ConvertTo-AFHtmlText { param($Text) [System.Net.WebUtility]::HtmlEncode([string]$Text) }

$summaryRows = New-Object System.Collections.Generic.List[object]
foreach ($type in 'User', 'Computer') {
    if ($AccountType -notin $type, 'Both') { continue }
    $ofType = @($sorted | Where-Object AccountType -eq $type)
    $summaryRows.Add([pscustomobject]@{ Finding = "$($type)s with no logon for $DaysInactive+ days"; Count = @($ofType | Where-Object LastLogon -ne 'Never').Count })
    $summaryRows.Add([pscustomobject]@{ Finding = "$($type)s never logged on (created $DaysInactive+ days ago)"; Count = @($ofType | Where-Object LastLogon -eq 'Never').Count })
}
if ($IncludeDisabled) {
    $summaryRows.Add([pscustomobject]@{ Finding = 'Of these, already disabled'; Count = @($sorted | Where-Object { -not $_.Enabled }).Count })
}
if ($AccountType -in 'User', 'Both') {
    $summaryRows.Add([pscustomobject]@{ Finding = 'Of these, password never expires (often service accounts)'; Count = $neverExpire })
}

$css = @'
<meta charset="utf-8">
<style>
body { font-family: "Segoe UI", Arial, sans-serif; margin: 24px; color: #1f2937; }
h1 { font-size: 22px; margin-bottom: 4px; } h2 { font-size: 17px; margin-top: 28px; }
p.meta { color: #4b5563; margin-top: 0; }
table { border-collapse: collapse; font-size: 13px; }
th, td { border: 1px solid #d1d5db; padding: 4px 8px; text-align: left; vertical-align: top; }
th { background: #f3f4f6; }
p.note { color: #6b7280; font-size: 12px; margin-top: 24px; }
</style>
'@

$scopeText = ($SearchBase | ForEach-Object { ConvertTo-AFHtmlText $_ }) -join '<br>'
$pre = '<h1>Stale Active Directory accounts</h1>' +
       "<p class='meta'>Run $($now.ToString('yyyy-MM-dd HH:mm')) by $(ConvertTo-AFHtmlText "$env:USERDOMAIN\$env:USERNAME") &middot; " +
       "Domain: $(ConvertTo-AFHtmlText $domain.DNSRoot) &middot; Threshold: $DaysInactive days &middot; " +
       "Accounts checked: $($seen.Count) &middot; Stale: $($sorted.Count)</p>" +
       "<p class='meta'>Scope:<br>$scopeText</p>" +
       '<h2>Summary</h2>'
$summaryHtml = ($summaryRows | ConvertTo-Html -Fragment) -join "`n"

if ($sorted.Count -gt 0) {
    $detailHtml = ($sorted |
        Select-Object AccountType, SamAccountName, Name, Enabled, LastLogon, DaysSinceLogon, WhenCreated,
                      PasswordNeverExpires, OperatingSystem, Description, Reason, DistinguishedName |
        ConvertTo-Html -Fragment) -join "`n"
} else {
    $detailHtml = '<p>No stale accounts found.</p>'
}

$post = "<p class='note'>Read-only report: nothing in Active Directory was changed. " +
        'Last logon comes from lastLogonTimestamp, which can be up to 14 days behind. ' +
        'Built-in Administrator, Guest, krbtgt, domain controllers and trust accounts are always left out. ' +
        'Confirm with the account owner before disabling anything.<br>' +
        'Free tool from AdminForge Labs &middot; https://adminforgelabs.gumroad.com</p>'

$page = "<!DOCTYPE html>`n<html>`n<head>`n<title>Stale AD accounts</title>`n$css`n</head>`n<body>`n" +
        $pre + $summaryHtml + '<h2>Accounts</h2>' + $detailHtml + $post + "`n</body>`n</html>"
$page | Out-File -LiteralPath $htmlFile -Encoding UTF8

Write-AFLog -Message "Report: $reportFile"
Write-AFLog -Message "HTML report: $htmlFile"

if ($PassThru) { $sorted }
