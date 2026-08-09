[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$SessionId,
    [string]$Project = "unspecified",
    [string]$Branch = "unknown",
    [ValidateSet("bug", "story", "task", "refactoring", "hotfix")]
    [string]$WorkType = "task",
    [ValidateSet("completed", "blocked", "in-progress")]
    [string]$Outcome = "in-progress",
    [string[]]$KeyFindings = @(),
    [string[]]$DecisionsMade = @(),
    [hashtable]$FilesChanged = @{},
    [string[]]$OpenQuestions = @(),
    [string]$Owner = "repo_analyst",
    [string]$Namespace = "default",
    [string]$RepoRoot = "."
)

$ErrorActionPreference = "Stop"

# Session content may contain <private>...</private> blocks that must never reach persistent storage.
function Remove-PrivateBlocks {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return $Text }
    return [regex]::Replace($Text, '(?s)<private>.*?</private>', '[REDACTED]')
}

$memoryRoot = Join-Path $RepoRoot "artifacts/memory"
$sessionDir = Join-Path (Join-Path $memoryRoot "sessions") $SessionId
New-Item -ItemType Directory -Path $sessionDir -Force | Out-Null

$cleanFindings = @($KeyFindings | ForEach-Object { Remove-PrivateBlocks $_ })
$cleanDecisions = @($DecisionsMade | ForEach-Object { Remove-PrivateBlocks $_ })
$cleanQuestions = @($OpenQuestions | ForEach-Object { Remove-PrivateBlocks $_ })

$dateIso = (Get-Date).ToUniversalTime().ToString("o")

$lines = New-Object System.Collections.Generic.List[string]
$lines.Add("session_id: `"$SessionId`"")
$lines.Add("date: `"$dateIso`"")
$lines.Add("project: `"$Project`"")
$lines.Add("branch: `"$Branch`"")
$lines.Add("namespace: `"$Namespace`"")
$lines.Add("owner: `"$Owner`"")
$lines.Add("work_type: `"$WorkType`"")
$lines.Add("outcome: `"$Outcome`"")
if ($cleanFindings.Count -eq 0) { $lines.Add("key_findings: []") } else { $lines.Add("key_findings:"); foreach ($f in $cleanFindings) { $lines.Add("  - `"$f`"") } }
if ($cleanDecisions.Count -eq 0) { $lines.Add("decisions_made: []") } else { $lines.Add("decisions_made:"); foreach ($d in $cleanDecisions) { $lines.Add("  - `"$d`"") } }
$lines.Add("files_changed:")
if ($FilesChanged.Count -eq 0) {
    $lines.Add("  {}")
}
else {
    foreach ($key in $FilesChanged.Keys) {
        $lines.Add("  `"$key`": `"$(Remove-PrivateBlocks $FilesChanged[$key])`"")
    }
}
if ($cleanQuestions.Count -eq 0) { $lines.Add("open_questions: []") } else { $lines.Add("open_questions:"); foreach ($q in $cleanQuestions) { $lines.Add("  - `"$q`"") } }

$summaryPath = Join-Path $sessionDir "summary.md"
Set-Content -LiteralPath $summaryPath -Value ($lines -join "`n") -Encoding UTF8

$observationsPath = Join-Path $sessionDir "observations.jsonl"
if (-not (Test-Path -LiteralPath $observationsPath)) {
    New-Item -ItemType File -Path $observationsPath | Out-Null
}

$keywordSource = (@($cleanFindings) + @($cleanDecisions) + @($Project, $WorkType)) -join " "
$indexEntry = [PSCustomObject]@{
    id           = $SessionId
    session_id   = $SessionId
    date         = $dateIso
    project      = $Project
    branch       = $Branch
    namespace    = $Namespace
    owner        = $Owner
    work_type    = $WorkType
    outcome      = $Outcome
    keywords     = $keywordSource
    summary_path = "artifacts/memory/sessions/$SessionId/summary.md"
}

$indexPath = Join-Path $memoryRoot "index.jsonl"
Add-Content -LiteralPath $indexPath -Value ($indexEntry | ConvertTo-Json -Depth 6 -Compress) -Encoding UTF8

$metaPath = Join-Path $memoryRoot "meta.yaml"
if (-not (Test-Path -LiteralPath $metaPath)) {
    @(
        "schema_version: 1",
        "created_at_utc: `"$dateIso`"",
        "updated_at_utc: `"$dateIso`""
    ) -join "`n" | Set-Content -LiteralPath $metaPath -Encoding UTF8
}
else {
    $metaText = Get-Content -LiteralPath $metaPath -Raw
    $metaText = [regex]::Replace($metaText, 'updated_at_utc:.*', "updated_at_utc: `"$dateIso`"")
    Set-Content -LiteralPath $metaPath -Value $metaText -Encoding UTF8
}

Write-Host "Session memory written: $summaryPath"
