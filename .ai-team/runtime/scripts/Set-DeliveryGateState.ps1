param(
    [ValidateSet("pending", "verified", "failed")]
    [string]$VerificationStatus = "pending",

    [ValidateRange(0.0, 1.0)]
    [double]$ConfidenceScore = 0.0,

    [string]$VerifiedBy = "",
    [string]$Notes = ""
)

$ErrorActionPreference = "Stop"

$statePath = Join-Path (Get-Location) ".ai-team/runtime/delivery-gate-state.json"
$stateDir = Split-Path -Parent $statePath
if (-not (Test-Path -LiteralPath $stateDir)) {
    New-Item -ItemType Directory -Path $stateDir -Force | Out-Null
}

$state = [ordered]@{
    verification_evidence_present = ($VerificationStatus -eq "verified")
    verification_status           = $VerificationStatus
    confidence_score               = $ConfidenceScore
    verified_by                    = $VerifiedBy
    verified_at                    = if ($VerificationStatus -eq "verified") { (Get-Date).ToString("o") } else { $null }
    notes                          = $Notes
}

$state | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $statePath -Encoding UTF8
Write-Host "DELIVERY GATE state updated: $VerificationStatus / confidence=$ConfidenceScore"
