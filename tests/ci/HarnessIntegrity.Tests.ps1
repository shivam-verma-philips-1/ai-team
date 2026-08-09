Describe "Harness integrity runtime" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." "..")).Path
        $updateScript = Join-Path $repoRoot ".ai-team" "runtime" "scripts" "Update-HarnessManifest.ps1"
        $assertScript = Join-Path $repoRoot "scripts" "ci" "Assert-HarnessIntegrity.ps1"
    }

    It "Update-HarnessManifest.ps1 parses cleanly" {
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($updateScript, [ref]$null, [ref]$errors)
        $errors.Count | Should -Be 0
    }

    It "Assert-HarnessIntegrity.ps1 parses cleanly" {
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($assertScript, [ref]$null, [ref]$errors)
        $errors.Count | Should -Be 0
    }

    It "shipped harness-manifest.json is valid JSON with a SHA256 file map" {
        $path = Join-Path $repoRoot ".ai-team" "runtime" "harness-manifest.json"
        $json = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        $json.algorithm | Should -Be "SHA256"
        @($json.files.PSObject.Properties).Count | Should -BeGreaterThan 0
    }

    It "shipped mcp-policy.json defaults to deny with explicit per-server actions" {
        $path = Join-Path $repoRoot ".ai-team" "runtime" "mcp-policy.json"
        $json = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        $json.default_action | Should -Be "deny"
        foreach ($server in $json.servers.PSObject.Properties) {
            $server.Value.action | Should -BeIn @("allow", "deny")
        }
    }

    It "Assert-HarnessIntegrity.ps1 passes against the real repository with no drift" {
        { & $assertScript -RepoRoot $repoRoot -OutputPath "artifacts/reports/ci/harness-integrity-report.json" } | Should -Not -Throw
    }

    Context "Drift detection (isolated fixture)" {
        BeforeAll {
            $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-harness-drift-$(New-Guid)"
            $runtimeDir = Join-Path $tmpDir ".ai-team" "runtime"
            New-Item -ItemType Directory -Path $runtimeDir -Force | Out-Null
            New-Item -ItemType Directory -Path (Join-Path $runtimeDir "scripts") -Force | Out-Null
            New-Item -ItemType Directory -Path (Join-Path $tmpDir ".ai-team" "powershell") -Force | Out-Null
            Copy-Item -LiteralPath $updateScript -Destination (Join-Path $runtimeDir "scripts" "Update-HarnessManifest.ps1")
            Copy-Item -LiteralPath (Join-Path $repoRoot ".ai-team" "powershell" "AITeam") -Destination (Join-Path $tmpDir ".ai-team" "powershell" "AITeam") -Recurse

            $trackedFile = Join-Path $tmpDir "fake.txt"
            Set-Content -LiteralPath $trackedFile -Value "original content" -Encoding UTF8 -NoNewline
            $originalHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $trackedFile).Hash

            $manifest = [PSCustomObject]@{
                generated_at_utc = (Get-Date).ToUniversalTime().ToString("o")
                algorithm        = "SHA256"
                files            = [PSCustomObject]@{ "fake.txt" = $originalHash }
            }
            $manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $runtimeDir "harness-manifest.json") -Encoding UTF8

            $policy = [PSCustomObject]@{
                default_action = "deny"
                servers        = [PSCustomObject]@{ github = [PSCustomObject]@{ action = "allow" } }
            }
            $policy | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $runtimeDir "mcp-policy.json") -Encoding UTF8

            $script:reportPath = "artifacts/reports/ci/harness-drift-test-report.json"
        }

        AfterAll {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It "reports no drift before the tracked file is modified" {
            & $assertScript -RepoRoot $tmpDir -OutputPath $script:reportPath | Out-Null
            $report = Get-Content -LiteralPath (Join-Path $tmpDir $script:reportPath) -Raw | ConvertFrom-Json
            ($report.results | Where-Object { $_.id -eq "HI-DRIFT-fake.txt" }).passed | Should -BeTrue
        }

        It "detects drift after the tracked file is modified without regenerating the manifest" {
            Set-Content -LiteralPath (Join-Path $tmpDir "fake.txt") -Value "tampered content" -Encoding UTF8 -NoNewline
            try { & $assertScript -RepoRoot $tmpDir -OutputPath $script:reportPath | Out-Null } catch { }
            $report = Get-Content -LiteralPath (Join-Path $tmpDir $script:reportPath) -Raw | ConvertFrom-Json
            ($report.results | Where-Object { $_.id -eq "HI-DRIFT-fake.txt" }).passed | Should -BeFalse
            $report.threshold_passed | Should -BeFalse
        }
    }

    Context "MCP policy default-allow rejection (isolated fixture)" {
        BeforeAll {
            $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-harness-policy-$(New-Guid)"
            $runtimeDir = Join-Path $tmpDir ".ai-team" "runtime"
            New-Item -ItemType Directory -Path $runtimeDir -Force | Out-Null
            New-Item -ItemType Directory -Path (Join-Path $tmpDir ".ai-team" "powershell") -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $repoRoot ".ai-team" "powershell" "AITeam") -Destination (Join-Path $tmpDir ".ai-team" "powershell" "AITeam") -Recurse

            $manifest = [PSCustomObject]@{ algorithm = "SHA256"; files = [PSCustomObject]@{} }
            $manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $runtimeDir "harness-manifest.json") -Encoding UTF8

            $policy = [PSCustomObject]@{
                default_action = "allow"
                servers        = [PSCustomObject]@{ github = [PSCustomObject]@{ action = "allow" } }
            }
            $policy | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $runtimeDir "mcp-policy.json") -Encoding UTF8

            $script:reportPath = "artifacts/reports/ci/harness-policy-test-report.json"
        }

        AfterAll {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It "flags a non-deny default_action as a failing check" {
            try { & $assertScript -RepoRoot $tmpDir -OutputPath $script:reportPath | Out-Null } catch { }
            $report = Get-Content -LiteralPath (Join-Path $tmpDir $script:reportPath) -Raw | ConvertFrom-Json
            ($report.results | Where-Object { $_.id -eq "HI004" }).passed | Should -BeFalse
        }
    }
}
