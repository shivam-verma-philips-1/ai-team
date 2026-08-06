Describe "Stop-slop integration" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." "..")).Path
        $workflowPath = Join-Path $repoRoot "ai-team" "WORKFLOW.github-copilot.yaml"
        $uiuxPromptPath = Join-Path $repoRoot "ai-team" "SENIOR_UI_UX_ENGINEER.prompt.md"
        $qaPromptPath = Join-Path $repoRoot "ai-team" "SENIOR_QA_ARCHITECT.prompt.md"
        $matrixPath = Join-Path $repoRoot "docs" "ANTHROPIC_SKILLS_ADOPTION_MATRIX.md"
        $adoptionDocPath = Join-Path $repoRoot "docs" "STOP_SLOP_ADOPTION.md"

        $workflow = Get-Content -LiteralPath $workflowPath -Raw
        $uiuxPrompt = Get-Content -LiteralPath $uiuxPromptPath -Raw
        $qaPrompt = Get-Content -LiteralPath $qaPromptPath -Raw
        $matrix = Get-Content -LiteralPath $matrixPath -Raw
        $adoptionDoc = Get-Content -LiteralPath $adoptionDocPath -Raw
    }

    It "workflow lists stop-slop in must_have skills" {
        $workflow | Should -Match '(?s)must_have:.*?- stop-slop'
    }

    It "workflow declares stop-slop trigger and required signals" {
        $workflow | Should -Match '(?ms)^\s*stop-slop:\s*$'
        $workflow | Should -Match 'slop_pattern_detection'
        $workflow | Should -Match 'copy_quality_score'
    }

    It "UI/UX prompt contains stop-slop audit and scorecard sections" {
        $uiuxPrompt | Should -Match '## stop-slop Skill:'
        $uiuxPrompt | Should -Match 'required_signal: slop_pattern_detection'
        $uiuxPrompt | Should -Match 'required_signal: copy_quality_score'
        $uiuxPrompt | Should -Match 'Readability Scorecard'
    }

    It "QA prompt verifies stop-slop output against both required signals" {
        $qaPrompt | Should -Match '### stop-slop Verification'
        $qaPrompt | Should -Match 'slop_pattern_detection'
        $qaPrompt | Should -Match 'copy_quality_score'
        $qaPrompt | Should -Match 'Slop Audit Gate'
        $qaPrompt | Should -Match 'Readability Scorecard Gate'
    }

    It "adoption matrix references stop-slop ownership" {
        $matrix | Should -Match 'stop-slop'
        $matrix | Should -Match 'SENIOR_UI_UX_ENGINEER'
        $matrix | Should -Match 'SENIOR_QA_ARCHITECT'
    }

    It "adoption document states the integration is distilled rather than vendored upstream" {
        Test-Path -LiteralPath $adoptionDocPath | Should -BeTrue
        $adoptionDoc | Should -Match 'does not currently vendors|do not currently vendor|distilled integration'
        $adoptionDoc | Should -Match 'SKILL\.md'
        $adoptionDoc | Should -Match 'references/phrases\.md'
    }
}