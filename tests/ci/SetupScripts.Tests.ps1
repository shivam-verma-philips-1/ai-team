Describe 'One-release compatibility shims' {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
        $setupScript = Join-Path $repoRoot 'setup-ai-team.ps1'
        $installScript = Join-Path $repoRoot 'install-ai-team-command.ps1'
    }

    It 'parses both compatibility scripts cleanly' {
        foreach ($script in @($setupScript, $installScript)) {
            $tokens = $null
            $errors = $null
            [void][System.Management.Automation.Language.Parser]::ParseFile($script, [ref]$tokens, [ref]$errors)
            ($errors | Measure-Object).Count | Should -Be 0
        }
    }

    It 'imports the exact one-release module version' {
        foreach ($script in @($setupScript, $installScript)) {
            $content = Get-Content -LiteralPath $script -Raw
            $content | Should -Match "RequiredModuleVersion\s*=\s*'5\.2\.0'"
            $content | Should -Match 'Import-Module.*-RequiredVersion'
        }
    }

    It 'does not install a mutable profile script or bypass execution policy' {
        $content = (Get-Content -LiteralPath $setupScript -Raw) + "`n" + (Get-Content -LiteralPath $installScript -Raw)
        $content | Should -Not -Match 'ExecutionPolicy\s+Bypass'
        $content | Should -Not -Match '\$PROFILE|CurrentUserAllHosts|AI_TEAM_SETUP_COMMAND'
    }

    It 'maps legacy setup switches without treating Force as hook consent' {
        $content = Get-Content -LiteralPath $setupScript -Raw
        $content | Should -Match '\[switch\]\$CreateMcpTemplate'
        $content | Should -Match '\[switch\]\$Force'
        $content | Should -Match '\[switch\]\$SkipArchitectureScaffold'
        $content | Should -Match '\[switch\]\$ApproveHooks'
        $content | Should -Match 'Force is retired and does not imply hook consent'
        $content | Should -Match 'Install-AITeamProject.*-ApproveHooks:\$ApproveHooks'
    }

    It 'rejects arbitrary offline source packages' {
        $content = Get-Content -LiteralPath $setupScript -Raw
        $content | Should -Match 'does not accept unsigned offline source paths'
    }
}
