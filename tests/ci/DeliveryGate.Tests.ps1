Describe "Delivery gate runtime" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." "..")).Path
        $setScript = Join-Path $repoRoot ".ai-team" "runtime" "scripts" "Set-DeliveryGateState.ps1"
        $hookScript = Join-Path $repoRoot ".ai-team" "runtime" "scripts" "Invoke-DeliveryGateHook.ps1"
        $doctorScript = Join-Path $repoRoot ".ai-team" "runtime" "scripts" "Invoke-HarnessDoctor.ps1"
    }

    It "Set-DeliveryGateState.ps1 parses cleanly" {
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($setScript, [ref]$null, [ref]$errors)
        $errors.Count | Should -Be 0
    }

    It "Invoke-DeliveryGateHook.ps1 parses cleanly" {
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($hookScript, [ref]$null, [ref]$errors)
        $errors.Count | Should -Be 0
    }

    It "Invoke-HarnessDoctor.ps1 parses cleanly" {
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($doctorScript, [ref]$null, [ref]$errors)
        $errors.Count | Should -Be 0
    }

    It "shipped delivery-gate-state.json defaults to pending / not present" {
        $path = Join-Path $repoRoot ".ai-team" "runtime" "delivery-gate-state.json"
        $json = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        $json.verification_evidence_present | Should -BeFalse
        $json.verification_status | Should -Be "pending"
    }

    It "delivery-gate.json hook file is valid JSON with a PreToolUse entry" {
        $path = Join-Path $repoRoot ".github" "hooks" "delivery-gate.json"
        Test-Path -LiteralPath $path | Should -BeTrue
        $json = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -Depth 10
        $json.hooks.PreToolUse.Count | Should -BeGreaterThan 0
    }

    Context "Set-DeliveryGateState.ps1 behavior" {
        BeforeAll {
            $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-delivery-set-$(New-Guid)"
            New-Item -ItemType Directory -Path $tmpDir | Out-Null
        }

        AfterAll {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It "writes verified state with confidence score" {
            Push-Location $tmpDir
            try {
                & $setScript -VerificationStatus "verified" -ConfidenceScore 0.97 -VerifiedBy "senior_qa_architect"
                $state = Get-Content -LiteralPath (Join-Path $tmpDir ".ai-team" "runtime" "delivery-gate-state.json") -Raw | ConvertFrom-Json
                $state.verification_evidence_present | Should -BeTrue
                $state.confidence_score | Should -Be 0.97
            }
            finally {
                Pop-Location
            }
        }
    }

    Context "Invoke-DeliveryGateHook.ps1 decisions" {
        BeforeAll {
            $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-delivery-hook-$(New-Guid)"
            New-Item -ItemType Directory -Path $tmpDir | Out-Null
        }

        AfterAll {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It "allows non-delivery actions without checking state" {
            $result = "read_file src/app.py" | & pwsh -NoProfile -ExecutionPolicy Bypass -File $hookScript | ConvertFrom-Json
            $result.hookSpecificOutput.permissionDecision | Should -Be "allow"
        }

        It "asks for confirmation when delivery-gate state file is missing" {
            Push-Location $tmpDir
            try {
                $result = "git push origin main" | & pwsh -NoProfile -ExecutionPolicy Bypass -File $hookScript | ConvertFrom-Json
                $result.hookSpecificOutput.permissionDecision | Should -Be "ask"
            }
            finally {
                Pop-Location
            }
        }

        It "denies delivery when verification_status is failed" {
            Push-Location $tmpDir
            try {
                & $setScript -VerificationStatus "failed" -ConfidenceScore 0.2
                $result = "git push origin main" | & pwsh -NoProfile -ExecutionPolicy Bypass -File $hookScript | ConvertFrom-Json
                $result.hookSpecificOutput.permissionDecision | Should -Be "deny"
            }
            finally {
                Pop-Location
            }
        }

        It "asks when confidence score is below the close threshold" {
            Push-Location $tmpDir
            try {
                & $setScript -VerificationStatus "verified" -ConfidenceScore 0.80
                $result = "git push origin main" | & pwsh -NoProfile -ExecutionPolicy Bypass -File $hookScript | ConvertFrom-Json
                $result.hookSpecificOutput.permissionDecision | Should -Be "ask"
            }
            finally {
                Pop-Location
            }
        }

        It "allows delivery when evidence present and confidence meets threshold" {
            Push-Location $tmpDir
            try {
                & $setScript -VerificationStatus "verified" -ConfidenceScore 0.97
                $result = "git push origin main" | & pwsh -NoProfile -ExecutionPolicy Bypass -File $hookScript | ConvertFrom-Json
                $result.hookSpecificOutput.permissionDecision | Should -Be "allow"
            }
            finally {
                Pop-Location
            }
        }
    }

    Context "Invoke-HarnessDoctor.ps1 never blocks" {
        It "exits 0 even against an empty repo root with no harness files" {
            $emptyDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-doctor-empty-$(New-Guid)"
            New-Item -ItemType Directory -Path $emptyDir | Out-Null
            try {
                & pwsh -NoProfile -ExecutionPolicy Bypass -File $doctorScript -RepoRoot $emptyDir | Out-Null
                $LASTEXITCODE | Should -Be 0
            }
            finally {
                Remove-Item -LiteralPath $emptyDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        It "exits 0 against the real repository" {
            & pwsh -NoProfile -ExecutionPolicy Bypass -File $doctorScript -RepoRoot $repoRoot | Out-Null
            $LASTEXITCODE | Should -Be 0
        }

        It "warns once when canonical hashing is unavailable instead of counting every file as drift" {
            $unhashedDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-doctor-no-hash-$(New-Guid)"
            New-Item -ItemType Directory -Path (Join-Path $unhashedDir ".ai-team/runtime") -Force | Out-Null
            try {
                Set-Content -LiteralPath (Join-Path $unhashedDir "sample.txt") -Value "sample" -Encoding UTF8
                $manifest = [ordered]@{ files = [ordered]@{ "sample.txt" = "not-a-real-hash" } }
                $manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $unhashedDir ".ai-team/runtime/harness-manifest.json") -Encoding UTF8
                $output = & pwsh -NoProfile -ExecutionPolicy Bypass -File $doctorScript -RepoRoot $unhashedDir 2>&1 | Out-String
                $LASTEXITCODE | Should -Be 0
                $output | Should -Match 'canonical hash unavailable'
                $output | Should -Not -Match '1 file\(s\) drifted'
            }
            finally {
                Remove-Item -LiteralPath $unhashedDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
}
