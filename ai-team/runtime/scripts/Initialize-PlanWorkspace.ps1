param(
    [Parameter(Mandatory = $true)]
    [string]$PlanFile
)

$ErrorActionPreference = "Stop"

function Get-PlanSlug {
    param([string]$Path)
    $name = [System.IO.Path]::GetFileNameWithoutExtension($Path)
    $slug = ($name.ToLowerInvariant() -replace '[^a-z0-9\-]+', '-').Trim('-')
    if ([string]::IsNullOrWhiteSpace($slug)) { $slug = "plan" }
    return $slug
}

if (-not (Test-Path -LiteralPath $PlanFile)) {
    throw "Plan file not found: $PlanFile"
}

$planFileFull = (Resolve-Path -LiteralPath $PlanFile).Path
$slug = Get-PlanSlug -Path $planFileFull
$workspaceRoot = Join-Path (Get-Location) "ai-team/runtime/work"
$workspace = Join-Path $workspaceRoot $slug

if (-not (Test-Path -LiteralPath $workspace)) {
    New-Item -ItemType Directory -Path $workspace -Force | Out-Null
}

$ledgerPath = Join-Path $workspace "progress.md"

if (-not (Test-Path -LiteralPath $ledgerPath)) {
    # First line is the identity contract: another plan's ledger never gets appended to.
    "# ledger — plan: $planFileFull" | Set-Content -LiteralPath $ledgerPath -Encoding UTF8
    Write-Host "Initialized fresh workspace: $workspace"
} else {
    $firstLine = Get-Content -LiteralPath $ledgerPath -TotalCount 1
    if ($firstLine -notmatch [regex]::Escape($planFileFull)) {
        throw "Ledger at $ledgerPath belongs to a different plan (first line: '$firstLine'). Refusing to reuse it."
    }
    Write-Host "Resuming existing workspace: $workspace"
}

Write-Output $workspace
