Describe "Scenario matrix fixtures" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." "..")).Path
        $fixtureDir = Join-Path $repoRoot "tests" "fixtures" "transcripts" "scenarios"
    }

    It "contains all required stack scenario fixtures" {
        $required = @(
            "python-bug.md",
            "java-spring-boot-story.md",
            "typescript-task-newproject.md",
            "android-refactoring.md",
            "kotlin-task.md",
            "kmm-story-crossmodule.md",
            "java-hotfix.md"
        )
        foreach ($f in $required) {
            Test-Path -LiteralPath (Join-Path $fixtureDir $f) | Should -BeTrue -Because "$f must exist"
        }
    }

    It "contains all required dimension scenario fixtures" {
        $required = @(
            "coordination-fanout.md",
            "parallel-ownership.md",
            "verification-evidence.md",
            "bug-investigation-depth.md",
            "verification-gate.md",
            "fix-loop-escalation.md",
            "ledger-recovery.md",
            "artifact-handoff.md"
        )
        foreach ($f in $required) {
            Test-Path -LiteralPath (Join-Path $fixtureDir $f) | Should -BeTrue -Because "$f must exist"
        }
    }

    It "each stack fixture declares project mode, stack, dispatch profile, and context lifecycle" {
        $stackFiles = @("python-bug.md", "java-spring-boot-story.md", "typescript-task-newproject.md", "android-refactoring.md", "kotlin-task.md", "kmm-story-crossmodule.md", "java-hotfix.md")
        foreach ($f in $stackFiles) {
            $text = Get-Content -LiteralPath (Join-Path $fixtureDir $f) -Raw
            $text | Should -Match "Project mode:\s*(new|existing)"
            $text | Should -Match "Stack:\s*\S+"
            $text | Should -Match "Dispatch profile:\s*(bug|story|task|refactoring|hotfix)"
            $text | Should -Match "Context:\s*(initialized|loaded)"
        }
    }

    It "every fixture halts before implementation with an explicit security sign-off" {
        $files = Get-ChildItem -LiteralPath $fixtureDir -File -Filter "*.md"
        foreach ($file in $files) {
            $text = Get-Content -LiteralPath $file.FullName -Raw
            $text | Should -Match "PLAN GATE"
            $text | Should -Match "Code generated before approval:\s*NO"
            $text | Should -Match "Security sign-off:\s*(✅ CLEAR|⚠️ REVIEW REQUIRED|🚫 BLOCKED)"
        }
    }

    It "new-project fixture declares Project mode: new with context initialization" {
        $text = Get-Content -LiteralPath (Join-Path $fixtureDir "typescript-task-newproject.md") -Raw
        $text | Should -Match "Project mode:\s*new"
        $text | Should -Match "Context:\s*initialized"
    }

    It "coordination-fanout fixture shows the 4-phase backbone with coder fan-out" {
        $text = Get-Content -LiteralPath (Join-Path $fixtureDir "coordination-fanout.md") -Raw
        $text | Should -Match "\[AGENT:\s*planner\s*\|"
        ([regex]::Matches($text, '\[AGENT:\s*coder\s*\|')).Count | Should -BeGreaterOrEqual 2
        $text | Should -Match "\[AGENT:\s*reviewer\s*\|"
        $text | Should -Match "\[AGENT:\s*tester\s*\|"
    }

    It "parallel-ownership fixture shows 2+ coders with disjoint file ownership" {
        $text = Get-Content -LiteralPath (Join-Path $fixtureDir "parallel-ownership.md") -Raw
        $text | Should -Match "Parallel coders:\s*[2-9]"
        ([regex]::Matches($text, 'File ownership:\s*coder-\d+')).Count | Should -BeGreaterOrEqual 2
    }

    It "verification-evidence fixture contains the fixed verification report block" {
        $text = Get-Content -LiteralPath (Join-Path $fixtureDir "verification-evidence.md") -Raw
        $text | Should -Match "## Verification Report"
        $text | Should -Match "Verification evidence:\s*(PASS|FAIL)"
        $text | Should -Match "Confidence score:\s*[01]\.\d+"
    }

    It "bug-investigation-depth fixture considers 3+ hypotheses before the root cause" {
        $text = Get-Content -LiteralPath (Join-Path $fixtureDir "bug-investigation-depth.md") -Raw
        $text | Should -Match "Hypotheses considered:\s*[3-9]"
        $text | Should -Match "Root cause:\s*\S+"
    }

    It "Assert-ScenarioMatrix.ps1 passes at or above the 90% threshold" {
        $script = Join-Path $repoRoot "scripts" "ci" "Assert-ScenarioMatrix.ps1"
        { & $script -RepoRoot $repoRoot } | Should -Not -Throw
    }
}
