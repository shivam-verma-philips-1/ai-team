Describe 'AI Team transactional package deployment' {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
        $moduleManifest = Join-Path $repoRoot '.ai-team/powershell/AITeam/AITeam.psd1'
        Get-Module -Name AITeam | Remove-Module -Force -ErrorAction SilentlyContinue
        Import-Module -Name $moduleManifest -Force
        Mock -ModuleName AITeam Test-AITeamRecoveryReleaseProof {
            param($ArtifactPath,$BundlePath,$ManifestPath,$Version,$SourceRef,$ArtifactHash,$BundleHash,$ManifestHash)
            [PSCustomObject]@{ manifest=(Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json -Depth 64);authorized_paths=@() }
        }

        function New-TestGitProject {
            $path = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-deploy-$(New-Guid)"
            New-Item -ItemType Directory -Path $path -Force | Out-Null
            & git -C $path init --quiet
            if ($LASTEXITCODE -ne 0) { throw 'Unable to initialize test Git repository.' }
            return $path
        }

        function Get-TestTreeDigest {
            param([Parameter(Mandatory)][string]$Path)
            $rows = foreach ($file in Get-ChildItem -LiteralPath $Path -File -Recurse -Force | Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' }) {
                $relative = [System.IO.Path]::GetRelativePath($Path, $file.FullName).Replace('\', '/')
                "$relative=$((Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash)"
            }
            return ($rows | Sort-Object) -join "`n"
        }

        function Install-TestPackage {
            param([string]$Path, [string]$PackageRoot = $repoRoot, [switch]$ApproveHooks, [string]$FailurePoint)
            $global:AITeamDeploymentTarget = $Path
            $global:AITeamDeploymentPackage = $PackageRoot
            $global:AITeamDeploymentApprove = $ApproveHooks.IsPresent
            $global:AITeamDeploymentFailure = $FailurePoint
            return InModuleScope AITeam { Invoke-AITeamTrustedTestInstall -Path $global:AITeamDeploymentTarget -PackageRoot $global:AITeamDeploymentPackage -ApproveHooks:$global:AITeamDeploymentApprove -FailurePoint $global:AITeamDeploymentFailure }
        }

        function New-LegacyScaffold {
            param([Parameter(Mandatory)][string]$Path, [string]$Version = '5.0')
            $workflow = @"
name: ai-team-multi-agent-workflow
platform: platform-neutral
version: "$Version"
work_card_states:
  states: [proposed, approved, in_progress, verified, closed]
prompt_sources:
    tech_lead: ai-team/TECH_LEAD.prompt.md
hooks:
    plan_gate_state_file: ai-team/runtime/plan-gate-state.json
  state_files:
        - ai-team/runtime/plan-gate-state.json
plan_gate_state_file: ai-team/runtime/plan-gate-state.json
"@
            $codex = @"
name: ai-team-codex-adapter
platform: codex
version: "$Version"
canonical_workflow: ai-team/WORKFLOW.yaml
activation:
  project_instructions: AGENTS.md
execution:
  runtime: codex_subagents
governance:
  instruction_gate: AGENTS.md
"@
            $readme = @"
# AI Team v$Version - Hybrid Multi-Agent SDLC System

Run setup-ai-team.ps1 -TargetProjectPath to install the workflow.
Project context is stored under ai-team/runtime/context/.
"@
                        New-Item -ItemType Directory -Path (Join-Path $Path 'ai-team') -Force | Out-Null
                        Set-Content -LiteralPath (Join-Path $Path 'ai-team/WORKFLOW.yaml') -Value $workflow -Encoding utf8 -NoNewline
                        Set-Content -LiteralPath (Join-Path $Path 'ai-team/WORKFLOW.codex.yaml') -Value $codex -Encoding utf8 -NoNewline
                        Set-Content -LiteralPath (Join-Path $Path 'ai-team/README.md') -Value $readme -Encoding utf8 -NoNewline

                        foreach ($shim in @('ai-team.ps1', 'setup-ai-team.ps1', 'install-ai-team-command.ps1')) {
                                Set-Content -LiteralPath (Join-Path $Path $shim) -Value '# legacy shim' -Encoding utf8 -NoNewline
                        }
        }
    }

    It 'migrates only a validated legacy scaffold and retains a transaction backup' {
        $target = New-TestGitProject
        try {
            New-LegacyScaffold -Path $target
            $oldWorkflow = Get-Content -LiteralPath (Join-Path $target 'ai-team/WORKFLOW.yaml') -Raw
            $result = Install-TestPackage -Path $target -ApproveHooks
            $result.exit_code | Should -Be 0 -Because ($result.errors -join '; ')
            (Get-Content -LiteralPath (Join-Path $target '.ai-team/WORKFLOW.yaml') -Raw) | Should -Match 'version:\s*"5\.2\.0"'
            Test-Path -LiteralPath (Join-Path $target 'ai-team/WORKFLOW.yaml') | Should -BeFalse
            $result.backup_path | Should -Not -BeNullOrEmpty
            Test-Path -LiteralPath $result.backup_path -PathType Container | Should -BeTrue
            (Get-Content -LiteralPath (Join-Path $target '.ai-team/WORKFLOW.yaml') -Raw) | Should -Not -Be $oldWorkflow
        }
        finally { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'keeps familiar but unproven files conflict-protected' {
        $target = New-TestGitProject
        try {
            New-Item -ItemType Directory -Path (Join-Path $target '.ai-team') -Force | Out-Null
            foreach ($name in @('WORKFLOW.yaml','WORKFLOW.codex.yaml','README.md')) {
                Set-Content -LiteralPath (Join-Path $target ".ai-team/$name") -Value 'user-owned content' -Encoding utf8 -NoNewline
            }
            $before = Get-TestTreeDigest -Path $target
            $result = Install-TestPackage -Path $target -ApproveHooks
            $result.exit_code | Should -Be 3
            $result.errors -join ' ' | Should -Match 'Existing unmanaged file conflicts'
            (Get-TestTreeDigest -Path $target) | Should -Be $before
        }
        finally { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'requires explicit hook consent and performs a healthy fresh install' {
        $target = New-TestGitProject
        try {
            $declined = Install-TestPackage -Path $target
            $declined.exit_code | Should -Be 3
            $declined.errors -join ' ' | Should -Match 'hook'
            Test-Path -LiteralPath (Join-Path $target '.ai-team') | Should -BeFalse

            $result = Install-TestPackage -Path $target -ApproveHooks
            $result.success | Should -BeTrue
            $result.exit_code | Should -Be 0
            Test-Path -LiteralPath (Join-Path $target '.git') | Should -BeTrue
            Test-Path -LiteralPath (Join-Path $target '.ai-team/runtime/harness-manifest.json') | Should -BeTrue
            Test-Path -LiteralPath (Join-Path $target '.ai-team/runtime/mcp-policy.json') | Should -BeTrue
            Test-Path -LiteralPath (Join-Path $target '.ai-team/templates/copilot-instructions.md') | Should -BeFalse
            $copilotInstructions = Get-Content -LiteralPath (Join-Path $target '.github/copilot-instructions.md') -Raw
            $copilotInstructions | Should -Match 'WORKFLOW\.github-copilot\.yaml'
            $copilotInstructions | Should -Not -Match 'Codex project instructions|WORKFLOW\.codex\.yaml'

            (Get-AITeamStatus -Path $target).exit_code | Should -Be 0
            (Invoke-AITeamDoctor -Path $target -Strict).exit_code | Should -Be 0

            $state = Get-Content -LiteralPath (Join-Path $target '.ai-team/runtime/deployments/install-state.json') -Raw | ConvertFrom-Json -Depth 32
            $state.PSObject.Properties.Name | Should -Be @('schema_version', 'installed_version')
            $state.installed_version | Should -Be '6.0.0'
        }
        finally { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'creates a new AI-ready Git workspace and rejects an existing non-empty non-Git directory' {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-new-ready-$(New-Guid)"
        $occupied = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-new-occupied-$(New-Guid)"
        try {
            $global:AITeamDeploymentPackage = $repoRoot
            Mock -ModuleName AITeam Resolve-AITeamVerifiedReleasePackage { [PSCustomObject]@{ version='5.2.0'; package_root=$global:AITeamDeploymentPackage } }
            $created = New-AITeamProject -Path $target -ApproveHooks
            $created.success | Should -BeTrue
            (& git -C $target rev-parse --is-inside-work-tree) | Should -Be 'true'
            (Invoke-AITeamDoctor -Path $target -Strict).exit_code | Should -Be 0

            New-Item -ItemType Directory -Path $occupied -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $occupied 'owner.txt') -Value 'keep' -NoNewline
            $rejected = New-AITeamProject -Path $occupied -ApproveHooks
            $rejected.exit_code | Should -Be 1
            Get-Content -LiteralPath (Join-Path $occupied 'owner.txt') -Raw | Should -Be 'keep'
            Test-Path -LiteralPath (Join-Path $occupied '.git') | Should -BeFalse
        }
        finally {
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $occupied -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'is byte-stable on repeat install and preserves all protected project state' {
        $target = New-TestGitProject
        try {
            (Install-TestPackage -Path $target -ApproveHooks).exit_code | Should -Be 0
            $protected = [ordered]@{
                '.ai-team/runtime/plan-gate-state.json' = '{"owner":"plan"}'
                '.ai-team/runtime/delivery-gate-state.json' = '{"owner":"delivery"}'
                '.ai-team/runtime/context/project/meta.yaml' = 'owner: context'
                '.ai-team/runtime/work/plan/ledger.json' = '{"owner":"work"}'
                '.ai-team/runtime/overrides/local.md' = 'owner override'
                '.ai-team/runtime/policies/local.md' = 'owner policy'
                '.ai-team/runtime/templates/local.md' = 'owner template'
                '.ai-team/architecture/adr/local.md' = 'owner architecture'
                '.ai-team/runbooks/local.md' = 'owner runbook'
                '.vscode/mcp.json' = '{"owner":"mcp"}'
            }
            foreach ($entry in $protected.GetEnumerator()) {
                $file = Join-Path $target $entry.Key
                New-Item -ItemType Directory -Path (Split-Path -Parent $file) -Force | Out-Null
                [System.IO.File]::WriteAllText($file, $entry.Value, [System.Text.UTF8Encoding]::new($false))
            }
            $before = @{}
            foreach ($entry in $protected.GetEnumerator()) { $before[$entry.Key] = [System.IO.File]::ReadAllBytes((Join-Path $target $entry.Key)) }

            $repeat = Install-TestPackage -Path $target -ApproveHooks
            $repeat.exit_code | Should -Be 0
            foreach ($entry in $protected.GetEnumerator()) {
                [Convert]::ToBase64String([System.IO.File]::ReadAllBytes((Join-Path $target $entry.Key))) | Should -Be ([Convert]::ToBase64String($before[$entry.Key]))
            }
        }
        finally { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'fails closed without writes for managed drift and malformed managed markers' {
        $target = New-TestGitProject
        try {
            (Install-TestPackage -Path $target -ApproveHooks).exit_code | Should -Be 0
            Add-Content -LiteralPath (Join-Path $target '.ai-team/WORKFLOW.yaml') -Value "`nproject edit"
            $before = Get-TestTreeDigest -Path $target
            $conflict = Install-TestPackage -Path $target -ApproveHooks
            $conflict.exit_code | Should -Be 3
            $conflict.errors -join ' ' | Should -Match 'modified|conflict|drift'
            (Get-TestTreeDigest -Path $target) | Should -Be $before

            Copy-Item -LiteralPath (Join-Path $repoRoot '.ai-team/WORKFLOW.yaml') -Destination (Join-Path $target '.ai-team/WORKFLOW.yaml') -Force
            Add-Content -LiteralPath (Join-Path $target 'AGENTS.md') -Value "`n<!-- BEGIN AI-TEAM MANAGED BLOCK -->"
            $before = Get-TestTreeDigest -Path $target
            $malformed = Install-TestPackage -Path $target -ApproveHooks
            $malformed.exit_code | Should -Be 3
            $malformed.errors -join ' ' | Should -Match 'Malformed managed block'
            (Get-TestTreeDigest -Path $target) | Should -Be $before
        }
        finally { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'rolls every committed file back when an injected commit failure occurs' {
        $target = New-TestGitProject
        try {
            $before = Get-TestTreeDigest -Path $target
            $global:AITeamDeploymentTarget = $target
            $global:AITeamDeploymentPackage = $repoRoot
            { InModuleScope AITeam {
                $plan = New-AITeamDeploymentPlan -Path $global:AITeamDeploymentTarget -PackageRoot $global:AITeamDeploymentPackage -ApproveHooks
                Invoke-AITeamDeploymentPlan -Plan $plan -ApproveHooks -FailurePoint 'after-intent:3'
            } } | Should -Throw -ExpectedMessage '*Injected deployment failure*'
            (Get-TestTreeDigest -Path $target) | Should -Be $before
            Test-Path -LiteralPath (Join-Path $target '.ai-team') | Should -BeFalse
        }
        finally {
            Remove-Variable -Name AITeamDeploymentTarget,AITeamDeploymentPackage -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'rejects junction traversal and hard-linked managed destinations before writing' {
        if (-not $IsWindows) { Set-ItResult -Skipped -Because 'Junction and managed-destination hard-link validation is Windows-specific'; return }
        $target = New-TestGitProject
        $external = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-external-$(New-Guid)"
        New-Item -ItemType Directory -Path $external -Force | Out-Null
        try {
            try { New-Item -ItemType Junction -Path (Join-Path $target '.github') -Target $external -ErrorAction Stop | Out-Null }
            catch { Set-ItResult -Skipped -Because "Junctions are unavailable: $($_.Exception.Message)"; return }
            $junctionResult = Install-TestPackage -Path $target -ApproveHooks
            $junctionResult.exit_code | Should -Be 3
            @(Get-ChildItem -LiteralPath $external -Force).Count | Should -Be 0

            Remove-Item -LiteralPath (Join-Path $target '.github') -Force
            New-Item -ItemType Directory -Path (Join-Path $target '.ai-team') -Force | Out-Null
            $outsideFile = Join-Path $external 'shared.yaml'
            Set-Content -LiteralPath $outsideFile -Value 'outside' -NoNewline
            try { New-Item -ItemType HardLink -Path (Join-Path $target '.ai-team/WORKFLOW.yaml') -Target $outsideFile -ErrorAction Stop | Out-Null }
            catch { Set-ItResult -Skipped -Because "Hard links are unavailable: $($_.Exception.Message)"; return }
            $hardLinkResult = Install-TestPackage -Path $target -ApproveHooks
            $hardLinkResult.exit_code | Should -Be 3
            Get-Content -LiteralPath $outsideFile -Raw | Should -Be 'outside'
        }
        finally {
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $external -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'recovers a stale deployment lock and retains bounded sibling deployment history' {
        if (-not $IsWindows) { Set-ItResult -Skipped -Because 'This lock-recovery fixture depends on Windows process/file semantics'; return }
        $target = New-TestGitProject
        try {
            $global:AITeamDeploymentTarget = $target
            $paths = InModuleScope AITeam {
                $deploymentPaths = Get-AITeamDeploymentPaths -Path $global:AITeamDeploymentTarget
                Initialize-AITeamSecureDirectory -Path $deploymentPaths.metadata_root
                $deploymentPaths
            }
            '{"process_id":2147483647,"started_at_utc":"2000-01-01T00:00:00Z"}' | Set-Content -LiteralPath $paths.lock_path -Encoding utf8 -NoNewline
            (Install-TestPackage -Path $target -ApproveHooks).exit_code | Should -Be 0
            Test-Path -LiteralPath $paths.lock_path | Should -BeFalse
            (Split-Path -Parent $paths.metadata_root) | Should -Be (Split-Path -Parent $target)
            @(Get-ChildItem -LiteralPath $paths.backup_root -Directory -ErrorAction SilentlyContinue).Count | Should -BeLessOrEqual 3
        }
        finally {
            Remove-Variable -Name AITeamDeploymentTarget -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue
            if ($paths -and (Test-Path -LiteralPath $paths.metadata_root)) { Remove-Item -LiteralPath $paths.metadata_root -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'previews and applies an unchanged attested stable update without rewriting files' {
        $target = New-TestGitProject
        try {
            (Install-TestPackage -Path $target -ApproveHooks).exit_code | Should -Be 0
            $global:AITeamDeploymentPackage = $repoRoot
            Mock -ModuleName AITeam Test-AITeamRemoteToolFloor { [PSCustomObject]@{ healthy = $true; errors = @() } }
            Mock -ModuleName AITeam Resolve-AITeamStableRelease { [PSCustomObject]@{ version = '6.0.0'; package_root = $global:AITeamDeploymentPackage; artifact_path = 'C:\verified\ai-team-6.0.0.zip'; bundle_path = 'C:\verified\ai-team-6.0.0.intoto.jsonl' } }
            Mock -ModuleName AITeam Test-AITeamReleaseAttestation { [PSCustomObject]@{ verified = $true; exit_code = 0; output = @(); command=[PSCustomObject]@{SourceRef='refs/tags/v6.0.0'} } }

            $preview = Update-AITeamProject -Path $target -Version '6.0.0' -WhatIf
            $preview.exit_code | Should -Be 2
            $preview.preview | Should -BeTrue
            @($preview.changed_files).Count | Should -Be 0

            $before = Get-TestTreeDigest -Path $target
            $applied = Update-AITeamProject -Path $target -Version '6.0.0' -ApproveHooks
            $applied.exit_code | Should -Be 0
            $applied.applied | Should -BeFalse
            @($applied.changed_files).Count | Should -Be 0
            (Get-TestTreeDigest -Path $target) | Should -Be $before
        }
        finally {
            Remove-Variable -Name AITeamDeploymentPackage -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'keeps compatibility scripts exact-versioned and fails before import without protected provenance' {
        $setup = Join-Path $repoRoot '.ai-team/setup-ai-team.ps1'
        $installer = Join-Path $repoRoot '.ai-team/install-ai-team-command.ps1'
        $setupText = Get-Content -LiteralPath $setup -Raw
        $installerText = Get-Content -LiteralPath $installer -Raw
        $setupText | Should -Match "RequiredModuleVersion\s*=\s*'6\.0\.0'"
        $installerText | Should -Match "RequiredModuleVersion\s*=\s*'6\.0\.0'"
        "$setupText`n$installerText" | Should -Not -Match 'ExecutionPolicy\s+Bypass'
        $installerText | Should -Not -Match '\$PROFILE|CurrentUserAllHosts|Set-Content.*profile'

        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-shim-failure-$(New-Guid)"
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $target 'owner.txt') -Value 'owner' -NoNewline
        try {
            $output = & pwsh -NoProfile -File $setup -TargetProjectPath $target -ApproveHooks 2>&1
            $LASTEXITCODE | Should -Be 1
            $output -join ' ' | Should -Match 'protected.*provenance'
            Get-Content -LiteralPath (Join-Path $target 'owner.txt') -Raw | Should -Be 'owner'
        }
        finally { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
