Describe "Mocked transcript fixtures" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." ".." )).Path
        $fixtureDir = Join-Path $repoRoot "tests" "fixtures" "transcripts"
    }

    It "contains all required flow fixtures" {
        $required = @("bug.md", "story.md", "task.md", "refactoring.md", "hotfix.md")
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
}
