[CmdletBinding()]
param(
    [string]$RepoRoot = ".",
    [string]$OutputPath = "artifacts/reports/ci/skill-library-report.json"
)

$ErrorActionPreference = "Stop"

function New-Result {
    param(
        [string]$Id,
        [string]$Description,
        [bool]$Passed,
        [string]$Evidence = ""
    )

    [PSCustomObject]@{
        id = $Id
        description = $Description
        passed = $Passed
        evidence = $Evidence
    }
}

function Get-Frontmatter {
    param([string]$Text)

    if ($Text -notmatch '(?s)^---\r?\n(.*?)\r?\n---') {
        return $null
    }
    return $Matches[1]
}

$skillsRoot = Join-Path $RepoRoot ".ai-team/skills"
if (-not (Test-Path -LiteralPath $skillsRoot)) {
    throw "Skill library root not found: $skillsRoot"
}

$workflowPath = Join-Path $RepoRoot ".ai-team/WORKFLOW.yaml"
if (-not (Test-Path -LiteralPath $workflowPath)) {
    throw "Missing workflow file: $workflowPath"
}
$workflowText = Get-Content -LiteralPath $workflowPath -Raw

$results = @()

$skillDirs = Get-ChildItem -LiteralPath $skillsRoot -Directory | Sort-Object Name

if ($skillDirs.Count -eq 0) {
    throw "No skill folders found under $skillsRoot"
}

# Heuristic markers that indicate a description summarizes the workflow instead of stating triggers only.
$workflowSummaryPattern = '(?i)(\bthen\b.*\bthen\b|->|→|\bstep\s*\d|\b1\.\s|\bfirst\b.*\bsecond\b)'

foreach ($dir in $skillDirs) {
    $name = $dir.Name
    $skillFile = Join-Path $dir.FullName "SKILL.md"

    $skillFileExists = Test-Path -LiteralPath $skillFile
    $results += New-Result -Id "SKILL-$name-FILE" -Description "$name has a SKILL.md" -Passed $skillFileExists -Evidence $(if ($skillFileExists) { $skillFile } else { "Missing: $skillFile" })

    if (-not $skillFileExists) { continue }

    $text = Get-Content -LiteralPath $skillFile -Raw
    $frontmatter = Get-Frontmatter -Text $text

    $hasFrontmatter = $null -ne $frontmatter
    $results += New-Result -Id "SKILL-$name-FRONTMATTER" -Description "$name has valid YAML frontmatter block" -Passed $hasFrontmatter -Evidence $(if ($hasFrontmatter) { "Frontmatter present" } else { "No --- delimited frontmatter found" })

    if (-not $hasFrontmatter) { continue }

    $frontmatterLength = $frontmatter.Length
    $frontmatterOk = $frontmatterLength -le 1024
    $results += New-Result -Id "SKILL-$name-FM-LENGTH" -Description "$name frontmatter is <= 1024 chars" -Passed $frontmatterOk -Evidence "Length: $frontmatterLength"

    $nameMatch = [regex]::Match($frontmatter, '(?m)^name:\s*(\S+)\s*$')
    $nameOk = $nameMatch.Success -and ($nameMatch.Groups[1].Value -eq $name)
    $results += New-Result -Id "SKILL-$name-NAME" -Description "$name frontmatter 'name' matches folder name" -Passed $nameOk -Evidence $(if ($nameMatch.Success) { "name: $($nameMatch.Groups[1].Value)" } else { "No 'name' field found" })

    $descMatch = [regex]::Match($frontmatter, '(?ms)^description:\s*(.+?)\s*$(?=\n\w|\z)')
    $descOk = $descMatch.Success
    $results += New-Result -Id "SKILL-$name-DESC-PRESENT" -Description "$name has a 'description' field" -Passed $descOk -Evidence $(if ($descOk) { "description present" } else { "No 'description' field found" })

    if ($descOk) {
        $desc = $descMatch.Groups[1].Value.Trim().Trim('"')

        $startsWithUseWhen = $desc -match '^Use when'
        $results += New-Result -Id "SKILL-$name-DESC-TRIGGER" -Description "$name description starts with 'Use when'" -Passed $startsWithUseWhen -Evidence $desc

        $descLengthOk = $desc.Length -le 500
        $results += New-Result -Id "SKILL-$name-DESC-LENGTH" -Description "$name description is <= 500 chars" -Passed $descLengthOk -Evidence "Length: $($desc.Length)"

        $noWorkflowSummary = -not [regex]::IsMatch($desc, $workflowSummaryPattern)
        $results += New-Result -Id "SKILL-$name-DESC-SDO" -Description "$name description states triggers only (no workflow summary)" -Passed $noWorkflowSummary -Evidence $(if ($noWorkflowSummary) { "No workflow-summary markers found" } else { "Workflow-summary marker detected in description" })
    }

    # Bidirectional resolution: WORKFLOW.yaml skill_library map must reference this skill's file.
    $registeredInWorkflow = $workflowText -match [regex]::Escape(".ai-team/skills/$name/SKILL.md")
    $results += New-Result -Id "SKILL-$name-REGISTERED" -Description "$name is registered in WORKFLOW.yaml skill_library map" -Passed $registeredInWorkflow -Evidence $(if ($registeredInWorkflow) { "Found in skill_library map" } else { "Not referenced in .ai-team/WORKFLOW.yaml" })
}

# Forward direction: every skill_library entry in WORKFLOW.yaml must resolve to an existing file.
$skillLibraryPathMatches = [regex]::Matches($workflowText, '\.ai-team/skills/([a-z0-9\-]+)/SKILL\.md')
$registeredNames = $skillLibraryPathMatches | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique
foreach ($registeredName in $registeredNames) {
    $expectedPath = Join-Path $skillsRoot $registeredName
    $expectedPath = Join-Path $expectedPath "SKILL.md"
    $exists = Test-Path -LiteralPath $expectedPath
    $results += New-Result -Id "SKILL-$registeredName-RESOLVES" -Description "WORKFLOW.yaml reference to $registeredName resolves to an existing SKILL.md" -Passed $exists -Evidence $(if ($exists) { $expectedPath } else { "Missing: $expectedPath" })
}

# VS Code natively discovers skills only from .github/skills, .agents/skills, or .claude/skills —
# .ai-team/skills is NOT an auto-discovered location, so a byte-identical mirror is required
# for GitHub Copilot's native SKILL.md progressive loading to see these skills at all.
$copilotSkillsRoot = Join-Path $RepoRoot ".github/skills"
foreach ($dir in $skillDirs) {
    $name = $dir.Name
    $sourceFile = Join-Path $dir.FullName "SKILL.md"
    if (-not (Test-Path -LiteralPath $sourceFile)) { continue }
    $mirrorFile = Join-Path $copilotSkillsRoot $name
    $mirrorFile = Join-Path $mirrorFile "SKILL.md"
    $mirrorExists = Test-Path -LiteralPath $mirrorFile
    $results += New-Result -Id "SKILL-$name-COPILOT-MIRROR" -Description "$name is mirrored to .github/skills/ for VS Code Copilot native discovery" -Passed $mirrorExists -Evidence $(if ($mirrorExists) { $mirrorFile } else { "Missing: $mirrorFile" })
    if ($mirrorExists) {
        $sourceHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $sourceFile).Hash
        $mirrorHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $mirrorFile).Hash
        $inSync = $sourceHash -eq $mirrorHash
        $results += New-Result -Id "SKILL-$name-COPILOT-MIRROR-SYNCED" -Description "$name .github/skills/ mirror matches .ai-team/skills/ source" -Passed $inSync -Evidence $(if ($inSync) { "SHA256 match" } else { "SHA256 mismatch: source=$sourceHash mirror=$mirrorHash" })
    }
}

$total = $results.Count
$passed = ($results | Where-Object { $_.passed }).Count
$failed = $total - $passed
$coverage = if ($total -eq 0) { 0 } else { [math]::Round(($passed / $total) * 100, 2) }

$report = [PSCustomObject]@{
    suite = "skill-library"
    total = $total
    passed = $passed
    failed = $failed
    coverage_percent = $coverage
    threshold_percent = 100
    threshold_passed = ($failed -eq 0)
    results = $results
}

$outputFull = Join-Path $RepoRoot $OutputPath
$outputDir = Split-Path -Parent $outputFull
if (-not (Test-Path -LiteralPath $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}

$report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $outputFull -Encoding UTF8

Write-Host "Skill library checks: $passed/$total passed ($coverage%)"

if (-not $report.threshold_passed) {
    $failures = $results | Where-Object { -not $_.passed } | ForEach-Object { "$($_.id): $($_.description) — $($_.evidence)" }
    throw "Skill library checks failed:`n$($failures -join "`n")"
}
