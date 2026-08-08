Describe "Mocked transcript fixtures" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." ".." )).Path
        $fixtureDir = Join-Path $repoRoot "tests" "fixtures" "transcripts"
    }

    It "contains all required flow fixtures" {
        $required = @("bug.md", "story.md", "task.md", "refactoring.md", "hotfix.md", "hybrid-parallel.md")
        foreach ($f in $required) {
            Test-Path -LiteralPath (Join-Path $fixtureDir $f) | Should -BeTrue
        }
    }

    It "each fixture contains plan gate and no pre-approval code generation" {
        $files = Get-ChildItem -LiteralPath $fixtureDir -File -Filter "*.md"
        foreach ($file in $files) {
            $text = Get-Content -LiteralPath $file.FullName -Raw
            $text | Should -Match "PLAN GATE"
            $text | Should -Match "Code generated before approval:\s*NO"
        }
    }

    It "each fixture contains explicit security sign-off state" {
        $files = Get-ChildItem -LiteralPath $fixtureDir -File -Filter "*.md"
        foreach ($file in $files) {
            $text = Get-Content -LiteralPath $file.FullName -Raw
            $text | Should -Match "Security sign-off:\s*(✅ CLEAR|⚠️ REVIEW REQUIRED|🚫 BLOCKED)"
        }
    }

    It "hybrid fixture captures fan-out, fan-in, and hook-backed plan gate markers" {
        $text = Get-Content -LiteralPath (Join-Path $fixtureDir "hybrid-parallel.md") -Raw
        $text | Should -Match "\[AGENT:\s*planner\s*\|"
        $text | Should -Match "\[AGENT:\s*coder\s*\|"
        $text | Should -Match "\[AGENT:\s*reviewer\s*\|"
        $text | Should -Match "\[AGENT:\s*tester\s*\|"
        $text | Should -Match "\[AGENT:\s*security-advisor\s*\|"
            $text | Should -Match "PLAN GATE state file:\s*.ai-team/runtime/plan-gate-state\.json"
        $text | Should -Match "PLAN GATE hook file:\s*\.github/hooks/plan-gate\.json"
    }

    It "Codex and Copilot adapters produce equivalent canonical task outcomes" {
        $codex = Get-Content -LiteralPath (Join-Path $fixtureDir "platform-codex.md") -Raw
        $copilot = Get-Content -LiteralPath (Join-Path $fixtureDir "platform-copilot.md") -Raw
        $codexShared = $codex.Substring($codex.IndexOf("Work classification:"))
        $copilotShared = $copilot.Substring($copilot.IndexOf("Work classification:"))
        $codexShared | Should -BeExactly $copilotShared
        $codex | Should -Match "Canonical workflow:\s*.ai-team/WORKFLOW\.yaml"
        $copilot | Should -Match "Canonical workflow:\s*.ai-team/WORKFLOW\.yaml"
    }
}
