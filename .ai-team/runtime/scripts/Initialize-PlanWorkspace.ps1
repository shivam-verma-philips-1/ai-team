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
$planDirectory = Split-Path -Parent $planFileFull
$projectRootText = (& git -C $planDirectory rev-parse --show-toplevel 2>$null | Select-Object -First 1)
if ([string]::IsNullOrWhiteSpace($projectRootText)) {
    throw "Unable to resolve the Git project root from plan file: $planFileFull"
}
$projectRoot = (Resolve-Path -LiteralPath $projectRootText.Trim()).Path
$workspaceRoot = Join-Path $projectRoot ".ai-team/runtime/work"
$workspace = Join-Path $workspaceRoot $slug

# The only pre-plan write allowed by the workflow is the exact ignored runtime
# cache.  Validate both the policy and every existing ancestor before creating
# anything so a linked path cannot redirect the cache outside the project.
$relativeWorkspaceRoot = [IO.Path]::GetRelativePath($projectRoot, $workspaceRoot).Replace('\', '/')
if ([IO.Path]::IsPathRooted($relativeWorkspaceRoot) -or $relativeWorkspaceRoot -ne '.ai-team/runtime/work') {
    throw "Plan workspace escaped the project root: $workspaceRoot"
}
$ignoreProbePath = Join-Path $relativeWorkspaceRoot $slug
$ignoreProbe = (& git -C $projectRoot check-ignore --quiet -- $ignoreProbePath 2>$null)
if ($LASTEXITCODE -ne 0) {
    throw "Plan workspace must be git-ignored before initialization: $relativeWorkspaceRoot"
}

$cursor = [IO.DirectoryInfo]$workspaceRoot
while ($null -ne $cursor) {
    if (Test-Path -LiteralPath $cursor.FullName) {
        $item = Get-Item -LiteralPath $cursor.FullName -Force -ErrorAction Stop
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw "Plan workspace contains a linked/reparse-point ancestor: $($cursor.FullName)"
        }
    }
    if ([IO.Path]::GetFullPath($cursor.FullName).TrimEnd('\', '/') -eq $projectRoot.TrimEnd('\', '/')) { break }
    $parent = Split-Path -Parent $cursor.FullName
    if ([string]::IsNullOrWhiteSpace($parent) -or $parent -eq $cursor.FullName) { break }
    $cursor = [IO.DirectoryInfo]$parent
}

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
