Describe "AI Team package trust foundation" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." "..")).Path
        $moduleManifest = Join-Path $repoRoot "powershell" "AITeam" "AITeam.psd1"
        $packageManifest = Join-Path $repoRoot "ai-team" "package-manifest.json"
        $releaseWorkflow = Join-Path $repoRoot ".github" "workflows" "ai-team-release.yml"
    }

    It "ships versioned package metadata with the required trust contract" {
        Test-Path -LiteralPath $moduleManifest | Should -BeTrue
        Test-Path -LiteralPath $packageManifest | Should -BeTrue

        $module = Test-ModuleManifest -Path $moduleManifest
        $module.Version | Should -Be ([version]"5.2.0")

        $manifest = Get-Content -LiteralPath $packageManifest -Raw | ConvertFrom-Json -Depth 16
        $manifest.package_version | Should -Be "5.2.0"
        $manifest.source.repository | Should -Be "shivam-verma-philips-1/ai-team"
        $manifest.source.signer_workflow | Should -Be "shivam-verma-philips-1/ai-team/.github/workflows/ai-team-release.yml"
        $manifest.minimum_tools.powershell | Should -Be "7.4.0"
        $manifest.minimum_tools.git | Should -Be "2.40.0"
        $manifest.minimum_tools.gh | Should -Be "2.96.0"
        @($manifest.managed_files).Count | Should -BeGreaterThan 0
        @($manifest.managed_files) | Should -Contain "ai-team.ps1"
        @($manifest.managed_files) | Should -Contain "setup-ai-team.ps1"
        @($manifest.managed_files) | Should -Contain "install-ai-team-command.ps1"
        @($manifest.mutable_paths).Count | Should -BeGreaterThan 0
        @($manifest.protected_paths).Count | Should -BeGreaterThan 0
        @($manifest.managed_text_blocks).Count | Should -BeGreaterThan 0
        $agentsBlock = @($manifest.managed_text_blocks | Where-Object path -eq 'AGENTS.md')[0]
        $copilotBlock = @($manifest.managed_text_blocks | Where-Object path -eq '.github/copilot-instructions.md')[0]
        $agentsBlock.source_path | Should -Be 'AGENTS.md'
        $copilotBlock.source_path | Should -Be 'ai-team/templates/copilot-instructions.md'
        $copilotBlock.source_path | Should -Not -Be $agentsBlock.source_path
        @($manifest.hooks).Count | Should -BeGreaterThan 0
        $manifest.hashes.algorithm | Should -Be "SHA256"
        @($manifest.hashes.files.PSObject.Properties).Count | Should -BeGreaterThan 0
        $manifest.hashes.files.PSObject.Properties.Name | Should -Contain "ai-team/runtime/plan-gate-state.json"
        $manifest.hashes.files.PSObject.Properties.Name | Should -Contain "ai-team/runtime/delivery-gate-state.json"
        @($manifest.protected_paths) | Should -Contain "ai-team/runtime/plan-gate-state.json"
        @($manifest.protected_paths) | Should -Contain "ai-team/runtime/delivery-gate-state.json"
        @($manifest.seed_assets.path) | Should -Contain "ai-team/runtime/plan-gate-state.json"
        @($manifest.seed_assets.path) | Should -Contain "ai-team/runtime/delivery-gate-state.json"
        @($manifest.seed_assets.copy_if_absent) | Should -Not -Contain $false
    }

    It "uses the same canonical hash for LF and CRLF text" {
        { Import-Module -Name $moduleManifest -Force -ErrorAction Stop } | Should -Not -Throw
        $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-canonical-hash-$(New-Guid)"
        New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
        try {
            $lfPath = Join-Path $tmpDir "lf.txt"
            $crlfPath = Join-Path $tmpDir "crlf.txt"
            [System.IO.File]::WriteAllText($lfPath, "one`ntwo`n", [System.Text.UTF8Encoding]::new($false))
            [System.IO.File]::WriteAllText($crlfPath, "one`r`ntwo`r`n", [System.Text.UTF8Encoding]::new($false))

            (Get-AITeamCanonicalHash -Path $lfPath) | Should -Be (Get-AITeamCanonicalHash -Path $crlfPath)
        }
        finally {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "validates the shipped package manifest against canonical hashes" {
        Import-Module -Name $moduleManifest -Force

        $result = Test-AITeamPackageManifest -PackageRoot $repoRoot -ManifestPath $packageManifest

        $result.healthy | Should -BeTrue
        $result.exit_code | Should -Be 0
        @($result.errors).Count | Should -Be 0
    }

    It "rejects incomplete hashes and mutable or protected managed-file overlap" {
        Import-Module -Name $moduleManifest -Force
        $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-manifest-validation-$(New-Guid)"
        New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
        try {
            $manifest = Get-Content -LiteralPath $packageManifest -Raw | ConvertFrom-Json -Depth 32
            $firstHash = @($manifest.hashes.files.PSObject.Properties)[0].Name
            $manifest.hashes.files.PSObject.Properties.Remove($firstHash)
            $truncatedPath = Join-Path $tmpDir "truncated.json"
            $manifest | ConvertTo-Json -Depth 32 | Set-Content -LiteralPath $truncatedPath -Encoding utf8 -NoNewline
            (Test-AITeamPackageManifest -PackageRoot $repoRoot -ManifestPath $truncatedPath).healthy | Should -BeFalse

            $manifest = Get-Content -LiteralPath $packageManifest -Raw | ConvertFrom-Json -Depth 32
            $manifest.hashes.files = [PSCustomObject]@{}
            $emptyPath = Join-Path $tmpDir "empty.json"
            $manifest | ConvertTo-Json -Depth 32 | Set-Content -LiteralPath $emptyPath -Encoding utf8 -NoNewline
            (Test-AITeamPackageManifest -PackageRoot $repoRoot -ManifestPath $emptyPath).healthy | Should -BeFalse

            $manifest = Get-Content -LiteralPath $packageManifest -Raw | ConvertFrom-Json -Depth 32
            $manifest.mutable_paths = @("AGENTS.md")
            $overlapPath = Join-Path $tmpDir "overlap.json"
            $manifest | ConvertTo-Json -Depth 32 | Set-Content -LiteralPath $overlapPath -Encoding utf8 -NoNewline
            (Test-AITeamPackageManifest -PackageRoot $repoRoot -ManifestPath $overlapPath).healthy | Should -BeFalse

            $manifest = Get-Content -LiteralPath $packageManifest -Raw | ConvertFrom-Json -Depth 32
            $manifest.protected_paths = @("AGENTS.md")
            $protectedOverlapPath = Join-Path $tmpDir "protected-overlap.json"
            $manifest | ConvertTo-Json -Depth 32 | Set-Content -LiteralPath $protectedOverlapPath -Encoding utf8 -NoNewline
            (Test-AITeamPackageManifest -PackageRoot $repoRoot -ManifestPath $protectedOverlapPath).healthy | Should -BeFalse
        }
        finally {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "treats install state as untrusted input" {
        Import-Module -Name $moduleManifest -Force
        $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-install-state-$(New-Guid)"
        New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
        try {
            $statePath = Join-Path $tmpDir "install-state.json"
            '{"installed_version":"999.999.999","managed_paths":["C:\\outside"]}' | Set-Content -LiteralPath $statePath -Encoding utf8 -NoNewline

            $state = Read-AITeamInstallState -Path $statePath
            $state.trusted | Should -BeFalse
            $state.data.installed_version | Should -Be "999.999.999"
        }
        finally {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "rejects paths escaping the package root and reparse-point traversal" {
        if (-not $IsWindows) { Set-ItResult -Skipped -Because 'Junction/reparse-point traversal validation is Windows-specific'; return }
        { Import-Module -Name $moduleManifest -Force -ErrorAction Stop } | Should -Not -Throw
        $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-safe-path-$(New-Guid)"
        New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
        try {
            { Resolve-AITeamPackagePath -RootPath $tmpDir -RelativePath "..\escape.txt" } | Should -Throw -ExpectedMessage "*escapes the allowed root*"

            $linkPath = Join-Path $tmpDir "linked"
            New-Item -ItemType Junction -Path $linkPath -Target $tmpDir | Out-Null
            { Resolve-AITeamPackagePath -RootPath $tmpDir -RelativePath "linked" } | Should -Throw -ExpectedMessage "*reparse point*"
            { Resolve-AITeamPackagePath -RootPath $tmpDir -RelativePath "linked\child.txt" } | Should -Throw -ExpectedMessage "*reparse point*"
        }
        finally {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "rejects case-different sibling escape on case-sensitive platforms" {
        if (-not $IsLinux) { return }

        Import-Module -Name $moduleManifest -Force
        $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-case-path-$(New-Guid)"
        $rootPath = Join-Path $tmpDir "PackageRoot"
        $siblingPath = Join-Path $tmpDir "packageroot"
        New-Item -ItemType Directory -Path $rootPath, $siblingPath -Force | Out-Null
        try {
            { Resolve-AITeamPackagePath -RootPath $rootPath -RelativePath "../packageroot/evil.txt" } | Should -Throw -ExpectedMessage "*escapes the allowed root*"
        }
        finally {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "rejects a dangling symbolic-link leaf where supported" {
        if (-not $IsLinux) { return }

        Import-Module -Name $moduleManifest -Force
        $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-dangling-link-$(New-Guid)"
        New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
        try {
            $linkPath = Join-Path $tmpDir "dangling.txt"
            [System.IO.File]::CreateSymbolicLink($linkPath, (Join-Path $tmpDir "missing.txt")) | Out-Null
            { Resolve-AITeamPackagePath -RootPath $tmpDir -RelativePath "dangling.txt" } | Should -Throw -ExpectedMessage "*reparse point*"
        }
        finally {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "includes protected gate-state defaults as copy-if-absent seed assets" {
        Import-Module -Name $moduleManifest -Force

        $managed = Get-AITeamManagedFileInventory -PackageRoot $repoRoot
        $withSeeds = Get-AITeamManagedFileInventory -PackageRoot $repoRoot -IncludeSeedAssets

        $managed | Should -Not -Contain "ai-team/runtime/plan-gate-state.json"
        $managed | Should -Not -Contain "ai-team/runtime/delivery-gate-state.json"
        $withSeeds | Should -Contain "ai-team/runtime/plan-gate-state.json"
        $withSeeds | Should -Contain "ai-team/runtime/delivery-gate-state.json"
    }

    It "constructs a release-tag-bound GitHub attestation verification command" {
        Import-Module -Name $moduleManifest -Force

        $command = New-AITeamAttestationVerificationCommand -ArtifactPath "C:\\downloads\\ai-team-5.2.0.zip" -BundlePath "C:\\downloads\\ai-team-5.2.0.intoto.jsonl" -ReleaseTag "v5.2.0"

        $command.FilePath | Should -Be "gh"
        $command.ArgumentList | Should -Contain "attestation"
        $command.ArgumentList | Should -Contain "verify"
        $command.ArgumentList | Should -Contain "--repo"
        $command.ArgumentList | Should -Contain "shivam-verma-philips-1/ai-team"
        $command.ArgumentList | Should -Contain "--signer-workflow"
        $command.ArgumentList | Should -Contain "shivam-verma-philips-1/ai-team/.github/workflows/ai-team-release.yml"
        $command.ArgumentList | Should -Contain "--source-ref"
        $command.ArgumentList | Should -Contain "refs/tags/v5.2.0"
        $command.ArgumentList | Should -Contain "--bundle"
    }

    It "keeps the release workflow tag-bound, environment-safe, and compatible with gh attestation download" {
        $content = Get-Content -LiteralPath $releaseWorkflow -Raw

        $content | Should -Match 'RELEASE_REF_NAME:\s*\$\{\{ github\.ref_name \}\}'
        $content | Should -Match 'RELEASE_REF_TYPE:\s*\$\{\{ github\.ref_type \}\}'
        $content | Should -Match 'RELEASE_REF:\s*\$\{\{ github\.ref \}\}'
        $content | Should -Match '\$env:RELEASE_REF_TYPE\s+-ne\s+["'']tag["'']'
        $content | Should -Match 'refs/tags/\$tag'
        $content | Should -Match 'Test-ModuleManifest'
        $content | Should -Match 'Get-AITeamManagedFileInventory -PackageRoot \$PWD -IncludeSeedAssets'
        $content | Should -Match 'gh attestation download .*--repo'
        $content | Should -Not -Match 'attestation download .*--bundle'
        $content | Should -Match 'Move-Item .*\.jsonl'
        $content | Should -Not -Match "run: gh release create '\$\{\{ github\.ref_name \}\}'"
        $content | Should -Match '(?ms)^  verify:.*?Invoke-CiVerification\.ps1.*?Invoke-Pester.*?^  release:\s*\r?\n    needs: verify'
        $content | Should -Match "if: needs\.verify\.result == 'success'"
    }
}
