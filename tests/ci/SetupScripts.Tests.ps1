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

    It "Invoke-PlanGateHook.ps1 parses cleanly" {
        $hookScript = Join-Path $repoRoot "scripts" "automation" "Invoke-PlanGateHook.ps1"
        Test-Path -LiteralPath $hookScript | Should -BeTrue
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($hookScript, [ref]$null, [ref]$errors)
        ($errors | Measure-Object).Count | Should -Be 0
    }

    It "Set-PlanGateState.ps1 parses cleanly" {
        $stateScript = Join-Path $repoRoot "scripts" "automation" "Set-PlanGateState.ps1"
        Test-Path -LiteralPath $stateScript | Should -BeTrue
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($stateScript, [ref]$null, [ref]$errors)
        ($errors | Measure-Object).Count | Should -Be 0
    }
}
