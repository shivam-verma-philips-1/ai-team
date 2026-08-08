param(
    [ValidateSet("pending", "approved", "rejected")]
    [string]$PlanStatus = "pending",

    [ValidateSet("CLEAR", "REVIEW_REQUIRED", "BLOCKED")]
    [string]$SecuritySignOff = "REVIEW_REQUIRED",

    [string]$ApprovedBy = "",
    [string]$Notes = ""
)

$ErrorActionPreference = "Stop"

$statePath = Join-Path (Get-Location) ".ai-team/runtime/plan-gate-state.json"
$stateDir = Split-Path -Parent $statePath
if (-not (Test-Path -LiteralPath $stateDir)) {
    New-Item -ItemType Directory -Path $stateDir -Force | Out-Null
}

$state = [ordered]@{
    approved = ($PlanStatus -eq "approved")
    plan_status = $PlanStatus
    security_sign_off = $SecuritySignOff
    approved_by = $ApprovedBy
    approved_at = if ($PlanStatus -eq "approved") { (Get-Date).ToString("o") } else { $null }
    notes = $Notes
}

$state | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $statePath -Encoding UTF8
Write-Host "PLAN GATE state updated: $PlanStatus / $SecuritySignOff"