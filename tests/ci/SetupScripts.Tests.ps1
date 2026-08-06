Describe "Setup scripts contracts" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." "..")).Path
        $setupScript = Join-Path $repoRoot "setup-ai-team.ps1"
        $installScript = Join-Path $repoRoot "install-ai-team-command.ps1"
    }

    It "setup-ai-team.ps1 parses cleanly" {
        $tokens = $null
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($setupScript, [ref]$tokens, [ref]$errors)
        ($errors | Measure-Object).Count | Should -Be 0
    }

    It "install-ai-team-command.ps1 parses cleanly" {
        $tokens = $null
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($installScript, [ref]$tokens, [ref]$errors)
        ($errors | Measure-Object).Count | Should -Be 0
    }

    It "setup-ai-team.ps1 includes workflow self-test verification instruction" {
        $content = Get-Content -LiteralPath $setupScript -Raw
        $content | Should -Match "test ai-team workflow"
    }

    It "setup-ai-team.ps1 references .github/agents scaffolding" {
        $content = Get-Content -LiteralPath $setupScript -Raw
        $content | Should -Match "agents"
        $content | Should -Match "targetGithubAgentsPath"
    }

    It "setup-ai-team.ps1 references .github/hooks scaffolding" {
        $content = Get-Content -LiteralPath $setupScript -Raw
        $content | Should -Match "hooks"
        $content | Should -Match "targetGithubHooksPath"
    }

    It "setup-ai-team.ps1 deploys plan-gate-state.json" {
        $content = Get-Content -LiteralPath $setupScript -Raw
        $content | Should -Match "plan-gate-state"
    }

    It "setup-ai-team.ps1 deploys canonical and thin adapter workflows" {
        $content = Get-Content -LiteralPath $setupScript -Raw
        $content | Should -Match '"WORKFLOW\.yaml"'
        $content | Should -Match '"WORKFLOW\.codex\.yaml"'
        $content | Should -Match '"WORKFLOW\.github-copilot\.yaml"'
    }

    It "setup-ai-team.ps1 installs a managed Codex AGENTS.md block" {
        $content = Get-Content -LiteralPath $setupScript -Raw
        $content | Should -Match 'BEGIN AI-TEAM MANAGED BLOCK'
        $content | Should -Match 'automatically use AI Team for engineering work'
        $content | Should -Match 'Set-ManagedTextBlock'
    }

    It "setup-ai-team.ps1 documents Codex and VS Code Copilot as full runtimes" {
        $content = Get-Content -LiteralPath $setupScript -Raw
        $content | Should -Match "Codex"
        $content | Should -Match "VS Code Copilot Chat"
        $content | Should -Match "WORKFLOW\.codex\.yaml"
        $content | Should -Match "WORKFLOW\.github-copilot\.yaml"
    }

    It "setup-ai-team.ps1 documents GitHub Copilot on github.com fallback behavior" {
        $content = Get-Content -LiteralPath $setupScript -Raw
        $content | Should -Match "GitHub Copilot on github.com"
        $content | Should -Match "manual orchestration contract"
    }

    It "install-ai-team-command.ps1 mentions GitHub CLI and GitHub web companion usage" {
        $content = Get-Content -LiteralPath $installScript -Raw
        $content | Should -Match "GitHub CLI"
        $content | Should -Match "GitHub web Copilot"
    }
}
