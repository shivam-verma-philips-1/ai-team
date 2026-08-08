Describe "Execution discipline (v5.2.0)" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." "..")).Path
        $workflowPath = Join-Path $repoRoot ".ai-team" "WORKFLOW.yaml"
        $workflowText = Get-Content -LiteralPath $workflowPath -Raw
        $scriptsDir = Join-Path $repoRoot ".ai-team" "runtime" "scripts"
    }

    It "WORKFLOW.yaml declares version 5.2.0" {
        $workflowText | Should -Match '(?m)^version:\s*"5\.2\.0"'
    }

    It "declares a skill_library map distinct from the legacy skill_activation_routing block" {
        $workflowText | Should -Match '(?m)^skill_library:'
        $workflowText | Should -Match 'activation_rule:\s*description_states_triggers_only'
    }

    It "declares execution_discipline with all required sub-blocks" {
        $workflowText | Should -Match '(?m)^execution_discipline:'
        foreach ($key in @("progress_ledger", "fix_loop", "artifact_handoff", "model_selection", "review_severity", "branch_lifecycle", "verification_gate")) {
            $workflowText | Should -Match "(?m)^\s*${key}:"
        }
    }

    It "caps the fix loop at 5 rounds, distinct from the 3-loop analysis budget" {
        $workflowText | Should -Match 'max_rounds:\s*5'
        $workflowText | Should -Match 'max_loops:\s*3'
    }

    It "forbids silent discard of fix-loop findings" {
        $workflowText | Should -Match 'silent_discard_forbidden:\s*true'
    }

    It "workflow contract report IDs are unique" {
        $assertScript = Join-Path $repoRoot "scripts" "ci" "Assert-WorkflowContracts.ps1"
        $outputPath = Join-Path ([System.IO.Path]::GetTempPath()) "workflow-contract-report-$(New-Guid).json"
        try {
            & pwsh -NoProfile -ExecutionPolicy Bypass -File $assertScript -RepoRoot $repoRoot -OutputPath $outputPath | Out-Null
            $report = Get-Content -LiteralPath $outputPath -Raw | ConvertFrom-Json
            @($report.results.id).Count | Should -Be (@($report.results.id | Sort-Object -Unique).Count)
        }
        finally {
            Remove-Item -LiteralPath $outputPath -Force -ErrorAction SilentlyContinue
        }
    }

    It "committed workflow contract evidence is repository-relative" {
        $reportPath = Join-Path $repoRoot "artifacts" "reports" "ci" "workflow-contract-report.json"
        $report = Get-Content -LiteralPath $reportPath -Raw | ConvertFrom-Json
        $absoluteEvidence = @($report.results.evidence | Where-Object { $_ -match '^(Path exists|Missing path):\s*(?:[A-Za-z]:\\|/)' })
        $absoluteEvidence.Count | Should -Be 0
    }

    It "ships the new runtime scripts for ledger, brief, and review-package handoff" {
        foreach ($script in @("Initialize-PlanWorkspace.ps1", "Write-ProgressLedger.ps1", "New-TaskBrief.ps1", "New-ReviewPackage.ps1", "Invoke-SessionStartHook.ps1")) {
            $path = Join-Path $scriptsDir $script
            Test-Path -LiteralPath $path | Should -BeTrue -Because "$script must exist"
            $errors = $null
            [void][System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$errors)
            $errors.Count | Should -Be 0 -Because "$script must parse cleanly"
        }
    }

    It "Initialize-PlanWorkspace.ps1 seeds a ledger with a plan-identity first line and resumes without duplicating it" {
        $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-ledger-test-$(New-Guid)"
        New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
        try {
            New-Item -ItemType Directory -Path (Join-Path $tmpDir 'docs/plans') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $tmpDir '.gitignore') -Value '.ai-team/runtime/work/' -Encoding UTF8
            & git -C $tmpDir init --quiet
            Push-Location (Join-Path $tmpDir 'docs')
            $planFile = Join-Path $tmpDir "docs/plans/plan.md"
            Set-Content -LiteralPath $planFile -Value "# Plan`n### Task 1: X`n- [ ] step" -Encoding UTF8

            $script = Join-Path $scriptsDir "Initialize-PlanWorkspace.ps1"
            $workspace1 = & $script -PlanFile $planFile | Select-Object -Last 1
            $workspace2 = & $script -PlanFile $planFile | Select-Object -Last 1

            $workspace1 | Should -Be $workspace2
            $ledgerLines = Get-Content -LiteralPath (Join-Path $workspace1 "progress.md")
            ($ledgerLines | Where-Object { $_ -match '^# ledger' }).Count | Should -Be 1
        }
        finally {
            Pop-Location
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "anchors task briefs to the plan header and global constraints" {
        $planFile = Join-Path $repoRoot "docs/plans/2026-08-07-ai-team-v5-2-lifecycle.md"
        $brief = & (Join-Path $scriptsDir "New-TaskBrief.ps1") -PlanFile $planFile -TaskNumber 1 | Select-Object -Last 1
        $text = Get-Content -LiteralPath $brief -Raw
        $text | Should -Match '(?m)^# Plan context'
        $text | Should -Match '(?m)^## Global constraints'
        $text | Should -Match 'Target version is `5\.2\.0`'
        $text | Should -Match '(?m)^### Task 1:'
    }

    It "review-package generator accepts task and requirements context" {
        $reviewScript = Get-Content -LiteralPath (Join-Path $scriptsDir "New-ReviewPackage.ps1") -Raw
        $reviewScript | Should -Match '\[int\]\$TaskNumber'
        $reviewScript | Should -Match '\[string\]\$RequirementsReference'
        $reviewScript | Should -Match '## Plan excerpt'
        $reviewScript | Should -Match '## Requirements reference'
    }

    It "fails review-package generation when native Git commands fail" {
        $reviewScript = Join-Path $scriptsDir "New-ReviewPackage.ps1"
        $planFile = Join-Path $repoRoot "docs/plans/2026-08-07-ai-team-v5-2-lifecycle.md"
        $output = @(& pwsh -NoProfile -File $reviewScript -PlanFile $planFile -Base 'not-a-real-commit' -Head 'HEAD' -TaskNumber 1 2>&1)
        $LASTEXITCODE | Should -Not -Be 0
        ($output -join "`n") | Should -Match 'Git command failed'
    }

    It "session-start hook script emits valid JSON when invoked as a child process" {
        $hookScript = Join-Path $scriptsDir "Invoke-SessionStartHook.ps1"
        $output = "payload" | & pwsh -NoProfile -File $hookScript
        { $output | ConvertFrom-Json } | Should -Not -Throw
    }
}
