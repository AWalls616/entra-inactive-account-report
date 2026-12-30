# Entra ID Inactive Account Report

A read-only PowerShell script that finds Microsoft Entra ID accounts that are stale, never used, or disabled, and exports them to a CSV for access review.

Stale accounts are a common audit finding and an easy target for attackers. This script gives an admin a quick list to review before deciding what to disable or remove. It changes nothing in the tenant.

## What it reports

Every account gets one status:

| Status | Meaning |
|---|---|
| Active | Signed in within the inactive threshold |
| Inactive | Last successful sign-in is older than the threshold |
| Never signed in | No successful sign-in on record |
| New account, not used yet | No sign-in yet, but created inside the grace window, so not flagged as a problem |
| Disabled | Account is disabled in Entra ID |

## Requirements

- PowerShell 7
- Microsoft Graph PowerShell SDK: `Install-Module Microsoft.Graph -Scope CurrentUser`
- Microsoft Entra ID P1 or P2 (sign-in activity data needs a premium licence)
- Graph permissions: `User.Read.All` and `AuditLog.Read.All`

## Usage

```powershell
Connect-MgGraph -TenantId "contoso.onmicrosoft.com" -Scopes "User.Read.All","AuditLog.Read.All"
./Get-InactiveAccounts.ps1 -TenantDomain "contoso.onmicrosoft.com"
```

| Parameter | Default | Purpose |
|---|---|---|
| `-TenantDomain` | required | Tenant to report on. The script stops if you are signed in to a different tenant. |
| `-DaysInactive` | 90 | Days without a sign-in before an account counts as inactive |
| `-NewAccountGraceDays` | 30 | Accounts younger than this are labelled new instead of never signed in |
| `-OutputPath` | `./output/inactive-accounts-<date>.csv` | Where the CSV is written |

## Example output

```
Summary
  Active                      1
  Disabled                    1
  New account, not used yet   5

Report saved to ./output/inactive-accounts-2026-12-30.csv
```

## Safety checks

Before reading anything, the script confirms that:
1. You are connected to Microsoft Graph
2. The signed-in account belongs to the tenant you named
3. The session has the permissions the report needs

## Testing in a lab tenant

`tools/New-LabTestUsers.ps1` creates a small set of test users (active, disabled, never signed in, and a service account) in a lab tenant so every status can be checked. It skips users that already exist. Do not run it in a production tenant.

## Notes

- Sign-in activity in Entra ID can lag behind real sign-ins by several hours or more.
- CSV reports are written to `output/`, which is excluded from Git so tenant data never gets committed.