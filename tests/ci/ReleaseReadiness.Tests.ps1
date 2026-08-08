Describe 'Release readiness documentation' {
    BeforeAll { $root = Split-Path $PSScriptRoot -Parent | Split-Path -Parent }
    It 'documents every public lifecycle command' {
        $text = Get-Content (Join-Path $root 'docs/COMMANDS_README.md') -Raw
        foreach ($command in 'new','install','status','update','preview','doctor','self-update') {
            $text | Should -Match "(?i)\b$command\b"
        }
    }
    It 'documents Codex pickup, capacity, trust, and protected state' {
        $text = Get-Content (Join-Path $root 'README.md') -Raw
        foreach ($term in 'AGENTS.md','subagent','capacity','attestation','master','preview','protected','exit code','recovery') {
            $text | Should -Match "(?i)$term"
        }
    }
    It 'keeps release metadata aligned at 5.2.0' {
        $workflow = Get-Content (Join-Path $root '.ai-team/WORKFLOW.yaml') -Raw
        $codex = Get-Content (Join-Path $root '.ai-team/WORKFLOW.codex.yaml') -Raw
        $copilot = Get-Content (Join-Path $root '.ai-team/WORKFLOW.github-copilot.yaml') -Raw
        $workflow | Should -Match 'version:\s*"5\.2\.0"'
        $codex | Should -Match 'version:\s*"5\.2\.0"'
        $copilot | Should -Match 'version:\s*"5\.2\.0"'
    }
    It 'contains migration and support references' {
        Test-Path (Join-Path $root 'docs/MIGRATION_5_2.md') | Should -BeTrue
        Test-Path (Join-Path $root 'docs/RUNTIME_SUPPORT_MATRIX.md') | Should -BeTrue
    }
}
