Describe "Skill library" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." "..")).Path
        $skillsRoot = Join-Path $repoRoot ".ai-team" "skills"
        $assertScript = Join-Path $repoRoot "scripts" "ci" "Assert-SkillLibrary.ps1"
    }

    It "Assert-SkillLibrary.ps1 parses cleanly" {
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($assertScript, [ref]$null, [ref]$errors)
        $errors.Count | Should -Be 0
    }

    It "contains all required v5.1 skill folders" {
        $required = @(
            "verification-before-completion",
            "test-driven-development",
            "systematic-debugging",
            "brainstorming",
            "requesting-code-review",
            "receiving-code-review",
            "writing-plans",
            "subagent-driven-development",
            "dispatching-parallel-agents",
            "using-git-worktrees",
            "finishing-a-development-branch",
            "writing-skills",
            "using-ai-team"
        )
        foreach ($name in $required) {
            Test-Path -LiteralPath (Join-Path $skillsRoot $name "SKILL.md") | Should -BeTrue -Because "$name/SKILL.md must exist"
        }
    }

    It "every SKILL.md has name/description frontmatter with name matching its folder" {
        $dirs = Get-ChildItem -LiteralPath $skillsRoot -Directory
        foreach ($dir in $dirs) {
            $text = Get-Content -LiteralPath (Join-Path $dir.FullName "SKILL.md") -Raw
            $text | Should -Match '(?m)^---\r?\n'
            $text | Should -Match "(?m)^name:\s*$([regex]::Escape($dir.Name))\s*$"
            $text | Should -Match '(?m)^description:\s*Use when'
        }
    }

    It "Assert-SkillLibrary.ps1 passes against the real repository" {
        { & $assertScript -RepoRoot $repoRoot -OutputPath "artifacts/reports/ci/skill-library-report.json" } | Should -Not -Throw
    }

    It "produces a report with 100% pass threshold" {
        & $assertScript -RepoRoot $repoRoot -OutputPath "artifacts/reports/ci/skill-library-report.json" | Out-Null
        $report = Get-Content -LiteralPath (Join-Path $repoRoot "artifacts/reports/ci/skill-library-report.json") -Raw | ConvertFrom-Json
        $report.failed | Should -Be 0
        $report.threshold_passed | Should -BeTrue
    }
}
