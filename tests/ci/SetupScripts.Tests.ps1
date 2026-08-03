Describe "Setup scripts contracts" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." ".." )).Path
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
}
