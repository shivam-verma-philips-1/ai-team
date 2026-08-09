param(
    [double]$MinConfidenceToClose = 0.95
)

$ErrorActionPreference = "Stop"

function New-HookResponse {
    param(
        [ValidateSet("allow", "ask", "deny")]
        [string]$Decision,
        [string]$Reason
    )

    @{
        hookSpecificOutput = @{
            hookEventName            = "PreToolUse"
            permissionDecision       = $Decision
            permissionDecisionReason = $Reason
        }
    } | ConvertTo-Json -Depth 4 -Compress
}

$rawInput = [Console]::In.ReadToEnd()

# Only guard actions that close out delivery (merge/push/PR-merge/explicit work-card close); routine edits stay under plan-gate.
$deliveryActionPattern = 'git\s+push|git\s+merge|gh\s+pr\s+merge|Close-WorkCard'

if ([string]::IsNullOrWhiteSpace($rawInput) -or $rawInput -notmatch $deliveryActionPattern) {
    Write-Output (New-HookResponse -Decision "allow" -Reason "Not a delivery-closing action")
    exit 0
}

$statePath = Join-Path (Get-Location) ".ai-team/runtime/delivery-gate-state.json"
if (-not (Test-Path -LiteralPath $statePath)) {
    Write-Output (New-HookResponse -Decision "ask" -Reason "DELIVERY GATE state file missing; confirm verification evidence before closing")
    exit 0
}

try {
    $state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json -Depth 10
}
catch {
    Write-Output (New-HookResponse -Decision "ask" -Reason "DELIVERY GATE state file is unreadable; confirm verification evidence before closing")
    exit 0
}

if ($state.verification_status -eq "failed") {
    Write-Output (New-HookResponse -Decision "deny" -Reason "Verification failed; delivery is blocked")
    exit 0
}

if (-not $state.verification_evidence_present) {
    Write-Output (New-HookResponse -Decision "ask" -Reason "Verification evidence not present yet; confirm before closing")
    exit 0
}

if ([double]$state.confidence_score -lt $MinConfidenceToClose) {
    Write-Output (New-HookResponse -Decision "ask" -Reason "Confidence score $($state.confidence_score) is below the close threshold $MinConfidenceToClose")
    exit 0
}

Write-Output (New-HookResponse -Decision "allow" -Reason "Verification evidence present and confidence meets threshold")
exit 0
