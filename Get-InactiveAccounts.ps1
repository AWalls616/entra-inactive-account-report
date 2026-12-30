<#
.SYNOPSIS
    Reports Entra ID accounts that are inactive, never used, or disabled.
.DESCRIPTION
    Read-only. Pulls every user with their last sign-in date from Microsoft Graph,
    labels each one, and writes a CSV report. It never changes any account.
.EXAMPLE
    ./Get-InactiveAccounts.ps1 -TenantDomain "contoso.onmicrosoft.com" -DaysInactive 90
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$TenantDomain,

    [ValidateRange(1, 365)]
    [int]$DaysInactive = 90,

    [string]$OutputPath = "./output/inactive-accounts-$(Get-Date -Format 'yyyy-MM-dd').csv",

    [ValidateRange(0, 365)]
    [int]$NewAccountGraceDays = 30

)

$ErrorActionPreference = 'Stop'

# --- Safety check 1: are we connected at all? ---
$context = Get-MgContext
if (-not $context) {
    throw "Not connected to Microsoft Graph. Run Connect-MgGraph first."
}

# --- Safety check 2: is it the right tenant? ---
if ($context.Account -notlike "*@$TenantDomain") {
    throw "Signed in as $($context.Account), which is not in $TenantDomain. Stopping."
}

# --- Safety check 3: do we have the permissions this script needs? ---
$needed  = @('User.Read.All', 'AuditLog.Read.All')
$missing = $needed | Where-Object {
    $_ -notin $context.Scopes -and
    ($_ -ne 'User.Read.All' -or 'User.ReadWrite.All' -notin $context.Scopes)
}
if ($missing) {
    throw "Missing Graph permission(s): $($missing -join ', '). Reconnect with -Scopes $($needed -join ',')"
}

Write-Host "Connected to $TenantDomain as $($context.Account). Inactive threshold: $DaysInactive days." -ForegroundColor Green
# --- Collect: every user, with only the fields the report needs ---
$properties = @(
    'Id', 'DisplayName', 'UserPrincipalName', 'AccountEnabled',
    'UserType', 'CreatedDateTime', 'SignInActivity'
)

Write-Host "Retrieving users..." -ForegroundColor Cyan
$users = Get-MgUser -All -Property $properties
Write-Host "Retrieved $($users.Count) users." -ForegroundColor Cyan

# --- Label: decide a status for every account ---
$now          = (Get-Date).ToUniversalTime()
$inactiveDate = $now.AddDays(-$DaysInactive)
$graceDate    = $now.AddDays(-$NewAccountGraceDays)

$report = foreach ($u in $users) {
    $lastSignIn = $u.SignInActivity.LastSuccessfulSignInDateTime

    $status = if (-not $u.AccountEnabled) {
        'Disabled'
    }
    elseif (-not $lastSignIn -and $u.CreatedDateTime -gt $graceDate) {
        'New account, not used yet'
    }
    elseif (-not $lastSignIn) {
        'Never signed in'
    }
    elseif ($lastSignIn -lt $inactiveDate) {
        'Inactive'
    }
    else {
        'Active'
    }

    [pscustomobject]@{
        DisplayName          = $u.DisplayName
        UserPrincipalName    = $u.UserPrincipalName
        UserType             = $u.UserType
        Enabled              = $u.AccountEnabled
        Status               = $status
        LastSuccessfulSignIn = $lastSignIn
        DaysSinceSignIn      = if ($lastSignIn) { [int]($now - $lastSignIn).TotalDays } else { $null }
        Created              = $u.CreatedDateTime
    }
}

# --- Export: write the full report to CSV ---
$outputFolder = Split-Path -Path $OutputPath -Parent
if ($outputFolder -and -not (Test-Path $outputFolder)) {
    New-Item -ItemType Directory -Path $outputFolder | Out-Null
}
$report | Sort-Object Status, DisplayName | Export-Csv -Path $OutputPath -NoTypeInformation

# --- Summary: how many accounts got each label ---
Write-Host ""
Write-Host "Summary" -ForegroundColor Cyan
$report | Group-Object Status | Sort-Object Name | ForEach-Object {
    Write-Host ("  {0,-27} {1}" -f $_.Name, $_.Count)
}
Write-Host ""
Write-Host "Report saved to $OutputPath" -ForegroundColor Green