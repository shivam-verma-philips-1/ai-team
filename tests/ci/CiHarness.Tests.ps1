Describe "CI verification harness" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." ".." )).Path
        $scriptsDir = Join-Path $repoRoot "scripts" "ci"
    }

    It "has all required CI scripts" {
        $required = @(
            "Assert-WorkflowContracts.ps1",
            "Assert-MockedTranscripts.ps1",
            "Assert-PolicySecurity.ps1",
            "Assert-HallucinationAndCost.ps1",
            "Assert-HarnessIntegrity.ps1",
            "Assert-ScenarioMatrix.ps1",
            "Assert-SkillLibrary.ps1",
            "Assert-RepositoryStructure.ps1",
            "Merge-CiReports.ps1",
            "Invoke-CiVerification.ps1",
            "Invoke-OptionalModelReview.ps1"
        )

        foreach ($file in $required) {
            $p = Join-Path $scriptsDir $file
            Test-Path -LiteralPath $p | Should -BeTrue -Because "$file must exist"
        }
    }

    It "has all required automation scripts for hybrid runtime" {
        $automDir = Join-Path $repoRoot ".ai-team" "runtime" "scripts"
        $required = @(
            "Invoke-PlanGateHook.ps1",
            "Set-PlanGateState.ps1",
            "Invoke-DeliveryGateHook.ps1",
            "Set-DeliveryGateState.ps1",
            "Update-HarnessManifest.ps1",
            "Invoke-HarnessDoctor.ps1",
            "Write-SessionMemory.ps1",
            "Search-SessionMemory.ps1",
            "Initialize-PlanWorkspace.ps1",
            "Write-ProgressLedger.ps1",
            "New-TaskBrief.ps1",
            "New-ReviewPackage.ps1",
            "Invoke-SessionStartHook.ps1"
        )

        foreach ($file in $required) {
            $p = Join-Path $automDir $file
            Test-Path -LiteralPath $p | Should -BeTrue -Because "$file must exist in .ai-team/runtime/scripts/"
        }
    }

    It "runs all verification suites successfully" {
        $script = Join-Path $scriptsDir "Invoke-CiVerification.ps1"
        & $script -RepoRoot $repoRoot

        $summary = Join-Path $repoRoot "artifacts" "reports" "ci" "summary.json"
        Test-Path -LiteralPath $summary | Should -BeTrue

        $parsed = Get-Content -LiteralPath $summary -Raw | ConvertFrom-Json
        $parsed.aggregate_rule_coverage_passed | Should -BeTrue
        [double]$parsed.aggregate_rule_coverage_percent | Should -BeGreaterOrEqual 90
    }
}
