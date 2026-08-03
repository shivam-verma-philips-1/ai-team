[CmdletBinding()]
param(
    [string]$RepoRoot = ".",
    [string]$OutputPath = "artifacts/reports/ci/ai-team-model-review.json"
)

$ErrorActionPreference = "Stop"

function Get-TrimmedFile {
    param([string]$Path, [int]$MaxChars = 6000)
    if (-not (Test-Path -LiteralPath $Path)) { return "[missing] $Path" }
    $text = Get-Content -LiteralPath $Path -Raw
    if ($text.Length -le $MaxChars) { return $text }
    return $text.Substring(0, $MaxChars) + "`n...[truncated]"
}

$openAiKey = $env:OPENAI_API_KEY
$anthropicKey = $env:ANTHROPIC_API_KEY

$provider = "none"
if (-not [string]::IsNullOrWhiteSpace($anthropicKey)) {
    $provider = "anthropic"
} elseif (-not [string]::IsNullOrWhiteSpace($openAiKey)) {
    $provider = "openai"
}

$report = [ordered]@{
    generated_at_utc = (Get-Date).ToUniversalTime().ToString("o")
    provider = $provider
    executed = $false
    summary = "No provider key present; skipped model-assisted review."
    findings = @()
}

if ($provider -eq "none") {
    $out = Join-Path $RepoRoot $OutputPath
    $dir = Split-Path -Parent $out
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $out -Encoding UTF8
    Write-Host "Model-assisted review skipped (no API key)."
    exit 0
}

$workflow = Get-TrimmedFile -Path (Join-Path $RepoRoot "ai-team/WORKFLOW.github-copilot.yaml")
$techLead = Get-TrimmedFile -Path (Join-Path $RepoRoot "ai-team/TECH_LEAD.prompt.md")
$security = Get-TrimmedFile -Path (Join-Path $RepoRoot "ai-team/SECURITY_ENGINEER.prompt.md")
$readme = Get-TrimmedFile -Path (Join-Path $RepoRoot "README.md")

$prompt = @"
You are reviewing an AI workflow repository.
Return strict JSON with this schema:
{
  "summary": "string",
  "findings": [
    {
      "severity": "high|medium|low",
      "category": "string",
      "file": "string",
      "issue": "string",
      "recommendation": "string"
    }
  ]
}

Review for:
1) chat auto-pickup contract reliability
2) flow completeness for bug/story/task/refactoring/hotfix
3) test and coverage gate sufficiency
4) hallucination/token-cost/auth/security/edge-case risks
5) CI enforcement quality

Files:
=== WORKFLOW.github-copilot.yaml ===
$workflow

=== TECH_LEAD.prompt.md ===
$techLead

=== SECURITY_ENGINEER.prompt.md ===
$security

=== README.md ===
$readme
"@

try {
    if ($provider -eq "openai") {
        $uri = "https://api.openai.com/v1/chat/completions"
        $body = @{
            model = "gpt-4o-mini"
            temperature = 0.1
            response_format = @{ type = "json_object" }
            messages = @(
                @{ role = "system"; content = "You are a strict CI reviewer. Return only valid JSON." },
                @{ role = "user"; content = $prompt }
            )
        } | ConvertTo-Json -Depth 8

        $resp = Invoke-RestMethod -Method Post -Uri $uri -Headers @{ Authorization = "Bearer $openAiKey" } -ContentType "application/json" -Body $body
        $content = $resp.choices[0].message.content
    }

    if ($provider -eq "anthropic") {
        $uri = "https://api.anthropic.com/v1/messages"
        $body = @{
            model = "claude-3-5-sonnet-latest"
            max_tokens = 1800
            temperature = 0.1
            messages = @(
                @{ role = "user"; content = $prompt }
            )
        } | ConvertTo-Json -Depth 8

        $resp = Invoke-RestMethod -Method Post -Uri $uri -Headers @{ "x-api-key" = $anthropicKey; "anthropic-version" = "2023-06-01" } -ContentType "application/json" -Body $body
        $content = ($resp.content | ForEach-Object { $_.text }) -join ""
    }

    $parsed = $content | ConvertFrom-Json
    $report.provider = $provider
    $report.executed = $true
    $report.summary = $parsed.summary
    $report.findings = $parsed.findings
}
catch {
    $report.provider = $provider
    $report.executed = $false
    $report.summary = "Model-assisted review failed: $($_.Exception.Message)"
    $report.findings = @()
}

$outPath = Join-Path $RepoRoot $OutputPath
$outDir = Split-Path -Parent $outPath
if (-not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}

$report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $outPath -Encoding UTF8
Write-Host "Model-assisted review completed. Provider=$provider Executed=$($report.executed)"
