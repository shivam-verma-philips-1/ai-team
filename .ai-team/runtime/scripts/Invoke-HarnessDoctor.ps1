[CmdletBinding()]
param(
    [string]$RepoRoot = "."
)

# Diagnostic only: reports harness health but never blocks and always exits 0.
$ErrorActionPreference = "Continue"

$modulePath = Join-Path $RepoRoot ".ai-team/powershell/AITeam/AITeam.psd1"
$canonicalHashAvailable = $false
if (-not (Test-Path -LiteralPath $modulePath)) {
    Write-Host "[DOCTOR: package-module = WARN] $modulePath"
}
else {
    try {
        Import-Module -Name $modulePath -Force -ErrorAction Stop
        $canonicalHashAvailable = $true
    }
    catch {
        Write-Host "[DOCTOR: package-module = WARN] $modulePath"
    }
}

function Write-DoctorCheck {
    param([string]$Name, [bool]$Ok, [string]$Detail = "")
    $status = if ($Ok) { "OK" } else { "WARN" }
    Write-Host "[DOCTOR: $Name = $status] $Detail"
}

$manifestPath = Join-Path $RepoRoot ".ai-team/runtime/harness-manifest.json"
$manifestOk = Test-Path -LiteralPath $manifestPath
Write-DoctorCheck -Name "harness-manifest" -Ok $manifestOk -Detail $manifestPath

if ($manifestOk) {
    try {
        $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -Depth 10
        if (-not $canonicalHashAvailable) {
            Write-DoctorCheck -Name "harness-manifest-drift" -Ok $false -Detail "canonical hash unavailable; drift verification skipped"
        }
        else {
            $driftCount = 0
            foreach ($prop in $manifest.files.PSObject.Properties) {
                $full = Join-Path $RepoRoot $prop.Name
                if (-not (Test-Path -LiteralPath $full)) { $driftCount++; continue }
                $actual = Get-AITeamCanonicalHash -Path $full
                if ($actual -ne $prop.Value) { $driftCount++ }
            }
            Write-DoctorCheck -Name "harness-manifest-drift" -Ok ($driftCount -eq 0) -Detail "$driftCount file(s) drifted"
        }
    }
    catch {
        Write-DoctorCheck -Name "harness-manifest-drift" -Ok $false -Detail "manifest unreadable: $($_.Exception.Message)"
    }
}

$policyPath = Join-Path $RepoRoot ".ai-team/runtime/mcp-policy.json"
$policyOk = Test-Path -LiteralPath $policyPath
Write-DoctorCheck -Name "mcp-policy" -Ok $policyOk -Detail $policyPath
if ($policyOk) {
    try {
        $policy = Get-Content -LiteralPath $policyPath -Raw | ConvertFrom-Json -Depth 10
        Write-DoctorCheck -Name "mcp-policy-default-deny" -Ok ($policy.default_action -eq "deny") -Detail "default_action=$($policy.default_action)"
    }
    catch {
        Write-DoctorCheck -Name "mcp-policy-default-deny" -Ok $false -Detail "policy unreadable: $($_.Exception.Message)"
    }
}

$planGatePath = Join-Path $RepoRoot ".ai-team/runtime/plan-gate-state.json"
Write-DoctorCheck -Name "plan-gate-state" -Ok (Test-Path -LiteralPath $planGatePath) -Detail $planGatePath

$deliveryGatePath = Join-Path $RepoRoot ".ai-team/runtime/delivery-gate-state.json"
Write-DoctorCheck -Name "delivery-gate-state" -Ok (Test-Path -LiteralPath $deliveryGatePath) -Detail $deliveryGatePath

$agentsDir = Join-Path $RepoRoot ".github/agents"
Write-DoctorCheck -Name "agents-directory" -Ok (Test-Path -LiteralPath $agentsDir) -Detail $agentsDir

$hooksDir = Join-Path $RepoRoot ".github/hooks"
Write-DoctorCheck -Name "hooks-directory" -Ok (Test-Path -LiteralPath $hooksDir) -Detail $hooksDir

$memoryDir = Join-Path $RepoRoot "artifacts/memory"
Write-DoctorCheck -Name "memory-store" -Ok (Test-Path -LiteralPath $memoryDir) -Detail "$memoryDir (created on first session write)"

Write-Host "[DOCTOR: diagnostic complete — this command never blocks and always exits 0]"
exit 0
