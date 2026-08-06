[CmdletBinding()]
param(
    [string]$RepoRoot = ".",
    [string]$OutputPath = "artifacts/reports/ci/harness-integrity-report.json"
)

$ErrorActionPreference = "Stop"

function Get-NormalizedTextSha256 {
    param([string]$Path)

    # Normalize line endings so integrity checks are OS-independent.
    $content = Get-Content -LiteralPath $Path -Raw
    $normalized = $content -replace "`r`n", "`n"
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($normalized)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash($bytes)
        return ([System.BitConverter]::ToString($hashBytes)).Replace("-", "")
    }
    finally {
        $sha.Dispose()
    }
}

function New-Check {
    param([string]$Id, [string]$Description, [bool]$Passed, [string]$Evidence = "")
    [PSCustomObject]@{ id = $Id; description = $Description; passed = $Passed; evidence = $Evidence }
}

$results = @()

$manifestPath = Join-Path $RepoRoot "ai-team/runtime/harness-manifest.json"
$manifestExists = Test-Path -LiteralPath $manifestPath
$results += New-Check -Id "HI001" -Description "Harness manifest exists" -Passed $manifestExists -Evidence "ai-team/runtime/harness-manifest.json"

if ($manifestExists) {
    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -Depth 10
    $results += New-Check -Id "HI002" -Description "Harness manifest declares SHA256 algorithm" -Passed ($manifest.algorithm -eq "SHA256") -Evidence "algorithm=$($manifest.algorithm)"

    # Drift detection: recompute each tracked file's hash and compare to the recorded fingerprint.
    foreach ($prop in $manifest.files.PSObject.Properties) {
        $rel = $prop.Name
        $expectedHash = $prop.Value
        $full = Join-Path $RepoRoot $rel
        if (-not (Test-Path -LiteralPath $full)) {
            $results += New-Check -Id "HI-DRIFT-$rel" -Description "Tracked harness file exists: $rel" -Passed $false -Evidence "Missing file"
            continue
        }
        $actualHash = Get-NormalizedTextSha256 -Path $full
        $results += New-Check -Id "HI-DRIFT-$rel" -Description "No drift detected: $rel" -Passed ($actualHash -eq $expectedHash) -Evidence "expected=$expectedHash actual=$actualHash"
    }
}
else {
    $results += New-Check -Id "HI002" -Description "Harness manifest declares SHA256 algorithm" -Passed $false -Evidence "Manifest missing"
}

$policyPath = Join-Path $RepoRoot "ai-team/runtime/mcp-policy.json"
$policyExists = Test-Path -LiteralPath $policyPath
$results += New-Check -Id "HI003" -Description "MCP policy file exists" -Passed $policyExists -Evidence "ai-team/runtime/mcp-policy.json"

if ($policyExists) {
    $policy = Get-Content -LiteralPath $policyPath -Raw | ConvertFrom-Json -Depth 10
    $results += New-Check -Id "HI004" -Description "MCP policy defaults to deny" -Passed ($policy.default_action -eq "deny") -Evidence "default_action=$($policy.default_action)"

    $serverProps = @($policy.servers.PSObject.Properties)
    $allExplicit = $true
    foreach ($sp in $serverProps) {
        if ($sp.Value.action -ne "allow" -and $sp.Value.action -ne "deny") { $allExplicit = $false }
    }
    $results += New-Check -Id "HI005" -Description "Every declared MCP server has an explicit allow/deny action" -Passed ($serverProps.Count -gt 0 -and $allExplicit) -Evidence "servers=$($serverProps.Count)"
}
else {
    $results += New-Check -Id "HI004" -Description "MCP policy defaults to deny" -Passed $false -Evidence "Policy missing"
    $results += New-Check -Id "HI005" -Description "Every declared MCP server has an explicit allow/deny action" -Passed $false -Evidence "Policy missing"
}

$updateScriptPath = Join-Path $RepoRoot "ai-team/runtime/scripts/Update-HarnessManifest.ps1"
$results += New-Check -Id "HI006" -Description "Update-HarnessManifest.ps1 exists" -Passed (Test-Path -LiteralPath $updateScriptPath) -Evidence "ai-team/runtime/scripts/Update-HarnessManifest.ps1"

$passed = ($results | Where-Object { $_.passed }).Count
$total = $results.Count
$failed = $total - $passed
$coverage = if ($total -eq 0) { 0 } else { [math]::Round(($passed / $total) * 100, 2) }

$report = [PSCustomObject]@{
    suite             = "harness-integrity"
    total             = $total
    passed            = $passed
    failed            = $failed
    coverage_percent  = $coverage
    threshold_percent = 90
    threshold_passed  = ($coverage -ge 90)
    results           = $results
}

$outputFull = Join-Path $RepoRoot $OutputPath
$outputDir = Split-Path -Parent $outputFull
if (-not (Test-Path -LiteralPath $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}

$report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $outputFull -Encoding UTF8
Write-Host "Harness integrity checks: $passed/$total passed ($coverage%)"

if (-not $report.threshold_passed) {
    throw "Harness integrity coverage below threshold: $coverage% < 90%"
}
