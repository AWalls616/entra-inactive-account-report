<#
.SYNOPSIS
    Creates a small set of test users in a LAB tenant for testing the inactive account report.

.DESCRIPTION
    Lab setup only. Refuses to run unless the signed-in account belongs to the tenant domain
    you pass in, so it can't create users in the wrong tenant by mistake.
    Supports -WhatIf to preview what it would create without changing anything.

.EXAMPLE
    ./tools/New-LabTestUsers.ps1 -TenantDomain contoso.onmicrosoft.com -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [string]$TenantDomain
)

# Safety check 1: must already be connected to Microsoft Graph.
$ctx = Get-MgContext
if (-not $ctx) { throw "Not connected. Run Connect-MgGraph first." }

# Safety check 2: the signed-in account must belong to the lab tenant domain.
if ($ctx.Account -notlike "*@$TenantDomain") {
    throw "Signed in as $($ctx.Account), which is not in $TenantDomain. Stopping."
}

# Generates a random 20-character password using a secure random number generator.
function New-RandomPassword {
    $chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#$%*?'
    -join (1..20 | ForEach-Object {
        $chars[[System.Security.Cryptography.RandomNumberGenerator]::GetInt32($chars.Length)]
    })
}

# The test users to create. Each one exists to test a different case in the report.
$testUsers = @(
    @{ Nick = 'test.active1';       Name = 'Test Active1';         Enabled = $true  }
    @{ Nick = 'test.active2';       Name = 'Test Active2';         Enabled = $true  }
    @{ Nick = 'test.neversignedin1'; Name = 'Test NeverSignedIn1'; Enabled = $true  }
    @{ Nick = 'test.neversignedin2'; Name = 'Test NeverSignedIn2'; Enabled = $true  }
    @{ Nick = 'test.disabled';      Name = 'Test Disabled';        Enabled = $false }
    @{ Nick = 'test.serviceaccount'; Name = 'Test ServiceAccount'; Enabled = $true  }
)

$results   = @()
$passwords = @()

foreach ($u in $testUsers) {
    $upn = "$($u.Nick)@$TenantDomain"

    # Skip users that already exist, so the script is safe to run twice.
    $existing = Get-MgUser -Filter "userPrincipalName eq '$upn'" -ErrorAction SilentlyContinue
    if ($existing) {
        $results += [pscustomobject]@{ User = $upn; Result = 'Already exists, skipped' }
        continue
    }

    # -WhatIf lands here: ShouldProcess returns false and nothing is created.
    if ($PSCmdlet.ShouldProcess($upn, 'Create test user')) {
        $pw = New-RandomPassword
        New-MgUser -DisplayName $u.Name `
                   -UserPrincipalName $upn `
                   -MailNickname ($u.Nick -replace '\.', '') `
                   -AccountEnabled:$u.Enabled `
                   -PasswordProfile @{ Password = $pw; ForceChangePasswordNextSignIn = $true } | Out-Null

        $results   += [pscustomobject]@{ User = $upn; Result = if ($u.Enabled) { 'Created' } else { 'Created (disabled)' } }
        $passwords += [pscustomobject]@{ User = $upn; TempPassword = $pw }
    }
}

# Summary table, safe to share.
$results | Format-Table -AutoSize

# Passwords are shown once on screen and never saved to a file.
if ($passwords.Count -gt 0) {
    Write-Host "`nTemporary passwords (shown once, not saved; do not share or commit):" -ForegroundColor Yellow
    $passwords | Format-Table -AutoSize
}
