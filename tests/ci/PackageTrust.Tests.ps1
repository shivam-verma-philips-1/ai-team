Describe "AI Team package trust foundation" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." "..")).Path
        $moduleManifest = Join-Path $repoRoot "powershell" "AITeam" "AITeam.psd1"
        $packageManifest = Join-Path $repoRoot "ai-team" "package-manifest.json"
    }

    It "ships versioned package metadata with the required trust contract" {
        Test-Path -LiteralPath $moduleManifest | Should -BeTrue
        Test-Path -LiteralPath $packageManifest | Should -BeTrue

        $module = Test-ModuleManifest -Path $moduleManifest
        $module.Version | Should -Be ([version]"5.2.0")

        $manifest = Get-Content -LiteralPath $packageManifest -Raw | ConvertFrom-Json -Depth 16
        $manifest.package_version | Should -Be "5.2.0"
        $manifest.source.repository | Should -Be "shivam-verma-philips-1/ai-team"
        $manifest.source.signer_workflow | Should -Be ".github/workflows/ai-team-release.yml"
        $manifest.minimum_tools.powershell | Should -Be "7.4.0"
        $manifest.minimum_tools.git | Should -Be "2.40.0"
        $manifest.minimum_tools.gh | Should -Be "2.96.0"
        @($manifest.managed_files).Count | Should -BeGreaterThan 0
        @($manifest.mutable_paths).Count | Should -BeGreaterThan 0
        @($manifest.protected_paths).Count | Should -BeGreaterThan 0
        @($manifest.managed_text_blocks).Count | Should -BeGreaterThan 0
        @($manifest.hooks).Count | Should -BeGreaterThan 0
        $manifest.hashes.algorithm | Should -Be "SHA256"
        @($manifest.hashes.files.PSObject.Properties).Count | Should -BeGreaterThan 0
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
        { Import-Module -Name $moduleManifest -Force -ErrorAction Stop } | Should -Not -Throw
        $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-safe-path-$(New-Guid)"
        New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
        try {
            { Resolve-AITeamPackagePath -RootPath $tmpDir -RelativePath "..\escape.txt" } | Should -Throw -ExpectedMessage "*escapes the allowed root*"

            $linkPath = Join-Path $tmpDir "linked"
            New-Item -ItemType Junction -Path $linkPath -Target $tmpDir | Out-Null
            { Resolve-AITeamPackagePath -RootPath $tmpDir -RelativePath "linked\child.txt" } | Should -Throw -ExpectedMessage "*reparse point*"
        }
        finally {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }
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
        $command.ArgumentList | Should -Contain ".github/workflows/ai-team-release.yml"
        $command.ArgumentList | Should -Contain "--source-ref"
        $command.ArgumentList | Should -Contain "refs/tags/v5.2.0"
        $command.ArgumentList | Should -Contain "--bundle"
    }
}
