[CmdletBinding()]
param(
    [string]$RepoRoot = ".",
    [string]$OutputPath = "ai-team/runtime/harness-manifest.json"
)

$ErrorActionPreference = "Stop"

function Get-NormalizedTextSha256 {
    param([string]$Path)

    # Normalize line endings so manifest hashes remain stable across Windows/Linux checkouts.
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

# Tracked files define the harness contract surface; add new prompt/workflow files here when introduced.
$trackedFiles = @(
    "AGENTS.md",
    "ai-team/WORKFLOW.yaml",
    "ai-team/WORKFLOW.codex.yaml",
    "ai-team/WORKFLOW.github-copilot.yaml",
    "ai-team/TECH_LEAD.prompt.md",
    "ai-team/REPO_ANALYST.prompt.md",
    "ai-team/SECURITY_ENGINEER.prompt.md",
    "ai-team/SENIOR_ARCHITECT.prompt.md",
    "ai-team/PRINCIPAL_ENGINEER.prompt.md",
    "ai-team/SENIOR_QA_ARCHITECT.prompt.md",
    "ai-team/SENIOR_DEV.prompt.md",
    "ai-team/SENIOR_UI_UX_ENGINEER.prompt.md",
    "ai-team/PERFORMANCE_ENGINEER.prompt.md",
    "ai-team/INFRASTRUCTURE_ENGINEER.prompt.md",
    ".github/hooks/plan-gate.json",
    ".github/hooks/delivery-gate.json",
    ".github/hooks/session-start.json",
    "ai-team/runtime/scripts/Invoke-PlanGateHook.ps1",
    "ai-team/runtime/scripts/Invoke-DeliveryGateHook.ps1",
    "ai-team/runtime/scripts/Invoke-SessionStartHook.ps1",
    "ai-team/runtime/scripts/Initialize-PlanWorkspace.ps1",
    "ai-team/runtime/scripts/Write-ProgressLedger.ps1",
    "ai-team/runtime/scripts/New-TaskBrief.ps1",
    "ai-team/runtime/scripts/New-ReviewPackage.ps1",
    "ai-team/skills/verification-before-completion/SKILL.md",
    "ai-team/skills/test-driven-development/SKILL.md",
    "ai-team/skills/systematic-debugging/SKILL.md",
    "ai-team/skills/brainstorming/SKILL.md",
    "ai-team/skills/requesting-code-review/SKILL.md",
    "ai-team/skills/receiving-code-review/SKILL.md",
    "ai-team/skills/writing-plans/SKILL.md",
    "ai-team/skills/subagent-driven-development/SKILL.md",
    "ai-team/skills/dispatching-parallel-agents/SKILL.md",
    "ai-team/skills/using-git-worktrees/SKILL.md",
    "ai-team/skills/finishing-a-development-branch/SKILL.md",
    "ai-team/skills/writing-skills/SKILL.md",
    "ai-team/skills/using-ai-team/SKILL.md"
)

$fileHashes = [ordered]@{}
foreach ($rel in $trackedFiles) {
    $full = Join-Path $RepoRoot $rel
    if (-not (Test-Path -LiteralPath $full)) {
        throw "Tracked harness file missing: $rel"
    }
    $fileHashes[$rel] = Get-NormalizedTextSha256 -Path $full
}

$manifest = [PSCustomObject]@{
    generated_at_utc = (Get-Date).ToUniversalTime().ToString("o")
    algorithm        = "SHA256"
    files            = $fileHashes
}

$outputFull = Join-Path $RepoRoot $OutputPath
$outputDir = Split-Path -Parent $outputFull
if (-not (Test-Path -LiteralPath $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}

$manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $outputFull -Encoding UTF8
Write-Host "Harness manifest written: $outputFull ($($fileHashes.Count) files)"
