Describe 'AI Team legacy refresh migration' {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
        $moduleManifest = Join-Path $repoRoot '.ai-team/powershell/AITeam/AITeam.psd1'
        Get-Module -Name AITeam | Remove-Module -Force -ErrorAction SilentlyContinue
        Import-Module -Name $moduleManifest -Force

        Mock -ModuleName AITeam Test-AITeamRecoveryReleaseProof {
            param($ArtifactPath,$BundlePath,$ManifestPath,$Version,$SourceRef,$ArtifactHash,$BundleHash,$ManifestHash)
            [PSCustomObject]@{
                manifest = (Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json -Depth 64)
                authorized_paths = @()
            }
        }

        function New-LegacyMigrationProject {
            $path = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-legacy-$(New-Guid)"
            New-Item -ItemType Directory -Path $path -Force | Out-Null
            & git -C $path init --quiet
            if ($LASTEXITCODE -ne 0) { throw 'Unable to initialize test Git repository.' }

            # Model a genuine pre-migration (v5.0/v5.1) install: the dot-less
            # `ai-team/` root folder plus root-level compatibility shim
            # scripts, and no `.ai-team/` folder anywhere. This is the real
            # legacy layout the production migration detector and retirement
            # logic must recognize and retire.
            $legacyRoot = Join-Path $path 'ai-team'
            Copy-Item -LiteralPath (Join-Path $global:LegacyMigrationPackageRoot '.ai-team') -Destination $legacyRoot -Recurse -Force
            Remove-Item -LiteralPath (Join-Path $legacyRoot 'package-manifest.json') -Force
            Remove-Item -LiteralPath (Join-Path $legacyRoot 'runtime/deployments') -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath (Join-Path $legacyRoot 'powershell') -Recurse -Force -ErrorAction SilentlyContinue
            foreach ($shim in @('ai-team.ps1', 'setup-ai-team.ps1', 'install-ai-team-command.ps1')) {
                Move-Item -LiteralPath (Join-Path $legacyRoot $shim) -Destination (Join-Path $path $shim) -Force
            }

            # Rewrite every internal `.ai-team/` cross-reference back to the
            # dot-less `ai-team/` form so the legacy signature markers match
            # what a real pre-migration project's content actually contains.
            $legacyFiles = @(Get-ChildItem -LiteralPath $legacyRoot -File -Recurse -Force) +
                @(Get-ChildItem -LiteralPath $path -File -Force | Where-Object { @('ai-team.ps1', 'setup-ai-team.ps1', 'install-ai-team-command.ps1') -contains $_.Name })
            foreach ($file in $legacyFiles) {
                $text = Get-Content -LiteralPath $file.FullName -Raw -ErrorAction SilentlyContinue
                if ($null -eq $text) { continue }
                $rewritten = $text -replace '\.ai-team/', 'ai-team/'
                if ($rewritten -ne $text) { [IO.File]::WriteAllText($file.FullName, $rewritten, [Text.UTF8Encoding]::new($false)) }
            }

            # Model the legacy v5.0/v5.1 scaffold accepted by the provenance
            # checker, while retaining the canonical structural markers.
            foreach ($relative in @('WORKFLOW.yaml', 'WORKFLOW.codex.yaml')) {
                $file = Join-Path $legacyRoot $relative
                $text = Get-Content -LiteralPath $file -Raw
                $text = $text -replace 'version:\s*"5\.2\.0"', 'version: "5.0.0"'
                [IO.File]::WriteAllText($file, $text, [Text.UTF8Encoding]::new($false))
            }
            $readme = Join-Path $legacyRoot 'README.md'
            $readmeText = (Get-Content -LiteralPath $readme -Raw) -replace '(?m)^# AI Team v5\.2', '# AI Team v5.0'
            if ($readmeText -notmatch '(?i)TargetProjectPath') { $readmeText += "`nTargetProjectPath`nruntime/context`n" }
            [IO.File]::WriteAllText($readme, $readmeText, [Text.UTF8Encoding]::new($false))
            return $path
        }

        function Install-LegacyProject {
            param(
                [Parameter(Mandatory)][string]$Path,
                [switch]$ApproveHooks,
                [string]$FailurePoint
            )
            $global:LegacyMigrationPath = $Path
            $global:LegacyMigrationApproveHooks = $ApproveHooks.IsPresent
            $global:LegacyMigrationFailurePoint = $FailurePoint
            return InModuleScope AITeam {
                Invoke-AITeamTrustedTestInstall -Path $global:LegacyMigrationPath -PackageRoot $global:LegacyMigrationPackageRoot -ApproveHooks:$global:LegacyMigrationApproveHooks -FailurePoint $global:LegacyMigrationFailurePoint
            }
        }

        function Get-LegacyTreeDigest {
            param([Parameter(Mandatory)][string]$Path)
            return (@(Get-ChildItem -LiteralPath $Path -File -Recurse -Force |
                    Where-Object FullName -NotMatch '[\\/]\.git[\\/]') |
                ForEach-Object {
                    $relative = [IO.Path]::GetRelativePath($Path, $_.FullName).Replace('\', '/')
                    "$relative=$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
                } | Sort-Object) -join "`n"
        }

        # Build an isolated, self-consistent package snapshot. This keeps the
        # migration tests valid while package-owned implementation files and
        # their attested manifest are being changed on the feature branch.
        $global:LegacyMigrationPackageRoot = Join-Path ([IO.Path]::GetTempPath()) "ai-team-legacy-package-$(New-Guid)"
        New-Item -ItemType Directory -Path $global:LegacyMigrationPackageRoot -Force | Out-Null
        foreach ($relative in @(Get-AITeamManagedFileInventory -PackageRoot $repoRoot -IncludeSeedAssets)) {
            $source = Join-Path $repoRoot $relative
            $destination = Join-Path $global:LegacyMigrationPackageRoot $relative
            New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
            Copy-Item -LiteralPath $source -Destination $destination -Force
        }
        $generatedManifest = New-AITeamPackageManifest -PackageRoot $global:LegacyMigrationPackageRoot -PackageVersion '5.2.0'
        $generatedManifest | ConvertTo-Json -Depth 64 | Set-Content -LiteralPath (Join-Path $global:LegacyMigrationPackageRoot '.ai-team/package-manifest.json') -Encoding utf8
    }

    AfterEach {
        if ($global:LegacyMigrationPath) {
            Remove-Item -LiteralPath $global:LegacyMigrationPath -Recurse -Force -ErrorAction SilentlyContinue
        }
        Remove-Variable -Name LegacyMigrationPath,LegacyMigrationApproveHooks,LegacyMigrationFailurePoint -Scope Global -ErrorAction SilentlyContinue
    }

    AfterAll {
        Remove-Item -LiteralPath $global:LegacyMigrationPackageRoot -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Variable -Name LegacyMigrationPackageRoot -Scope Global -ErrorAction SilentlyContinue
    }

    It 'migrates a validated legacy scaffold, backs up replaced files, and preserves project state' {
        $target = New-LegacyMigrationProject
        $protected = [ordered]@{
            '.ai-team/runtime/context/project/meta.yaml' = 'owner: context'
            '.ai-team/runtime/context/project/requirements.md' = '# requirements\nkeep'
            '.ai-team/runtime/work/tasks.json' = '{"done":["T-1"],"pending":["T-2"]}'
            '.ai-team/runtime/work/plan/active.md' = '# active plan\nkeep'
            '.ai-team/runtime/plan-gate-state.json' = '{"state":"approved","owner":"project"}'
            '.ai-team/runtime/delivery-gate-state.json' = '{"state":"in_progress","owner":"project"}'
            '.ai-team/runtime/overrides/local.md' = 'project override'
            '.ai-team/runtime/policies/local.md' = 'project policy'
            '.ai-team/architecture/adr/project.md' = 'project architecture'
            '.ai-team/runbooks/project.md' = 'project runbook'
            '.vscode/mcp.json' = '{"mcp":{"owner":"project"}}'
            'project-notes.md' = 'do not remove'
        }
        try {
            # Make one package-owned legacy file differ so the migration has a
            # concrete replacement to back up and verify.
            $legacyManaged = Join-Path $target '.ai-team/TECH_LEAD.prompt.md'
            New-Item -ItemType Directory -Path (Split-Path -Parent $legacyManaged) -Force | Out-Null
            Set-Content -LiteralPath $legacyManaged -Value '# legacy tech lead content' -NoNewline

            foreach ($entry in $protected.GetEnumerator()) {
                $file = Join-Path $target $entry.Key
                New-Item -ItemType Directory -Path (Split-Path -Parent $file) -Force | Out-Null
                [IO.File]::WriteAllText($file, $entry.Value, [Text.UTF8Encoding]::new($false))
            }

            # Project-owned instructions are allowed to coexist with the managed
            # block and must retain their surrounding content.
            $agents = Join-Path $target 'AGENTS.md'
            Set-Content -LiteralPath $agents -Value "# Project instructions`nkeep this content`n" -NoNewline

            $before = @{}
            foreach ($entry in $protected.GetEnumerator()) {
                $before[$entry.Key] = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $target $entry.Key)))
            }

            $result = Install-LegacyProject -Path $target -ApproveHooks
            $result.exit_code | Should -Be 0 -Because ($result.errors -join '; ')
            $result.success | Should -BeTrue
            Test-Path -LiteralPath (Join-Path $target '.ai-team/package-manifest.json') -PathType Leaf | Should -BeTrue
            Test-Path -LiteralPath (Join-Path $target '.ai-team/runtime/deployments/install-state.json') -PathType Leaf | Should -BeTrue
            Test-Path -LiteralPath $result.backup_path -PathType Container | Should -BeTrue
            Test-Path -LiteralPath (Join-Path $result.backup_path '.ai-team/TECH_LEAD.prompt.md') -PathType Leaf | Should -BeTrue
            Get-Content -LiteralPath (Join-Path $result.backup_path '.ai-team/TECH_LEAD.prompt.md') -Raw | Should -Be '# legacy tech lead content'
            Get-Content -LiteralPath (Join-Path $target '.ai-team/TECH_LEAD.prompt.md') -Raw | Should -Be (Get-Content -LiteralPath (Join-Path $global:LegacyMigrationPackageRoot '.ai-team/TECH_LEAD.prompt.md') -Raw)
            Get-Content -LiteralPath $agents -Raw | Should -Match 'keep this content'

            # The retired dot-less legacy scaffold and its root shim scripts
            # must not be left behind alongside the new `.ai-team/` layout.
            Test-Path -LiteralPath (Join-Path $target 'ai-team.ps1') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $target 'setup-ai-team.ps1') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $target 'install-ai-team-command.ps1') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $target 'ai-team/WORKFLOW.yaml') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $target 'ai-team/TECH_LEAD.prompt.md') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $target 'ai-team/skills') | Should -BeFalse

            foreach ($entry in $protected.GetEnumerator()) {
                [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $target $entry.Key))) | Should -Be $before[$entry.Key]
            }

            # A second refresh is idempotent and must not rewrite project state.
            $repeatBefore = Get-LegacyTreeDigest -Path $target
            $repeat = Install-LegacyProject -Path $target -ApproveHooks
            $repeat.exit_code | Should -Be 0 -Because ($repeat.errors -join '; ')
            Get-LegacyTreeDigest -Path $target | Should -Be $repeatBefore
        }
        finally { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'fails closed for an incomplete or ambiguous legacy signature without writes' {
        $target = Join-Path ([IO.Path]::GetTempPath()) "ai-team-legacy-ambiguous-$(New-Guid)"
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        & git -C $target init --quiet
        try {
            New-Item -ItemType Directory -Path (Join-Path $target '.ai-team') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $target '.ai-team/WORKFLOW.yaml') -Value 'owner workflow' -NoNewline
            Set-Content -LiteralPath (Join-Path $target '.ai-team/WORKFLOW.codex.yaml') -Value 'owner adapter' -NoNewline
            Set-Content -LiteralPath (Join-Path $target '.ai-team/README.md') -Value 'owner readme' -NoNewline
            Set-Content -LiteralPath (Join-Path $target '.ai-team/custom.md') -Value 'keep' -NoNewline
            $before = Get-LegacyTreeDigest -Path $target

            $result = Install-LegacyProject -Path $target -ApproveHooks
            $result.exit_code | Should -Be 3
            $result.errors -join ' ' | Should -Match 'conflict|legacy|provenance|unmanaged'
            Get-LegacyTreeDigest -Path $target | Should -Be $before
            Test-Path -LiteralPath (Join-Path $target '.ai-team/package-manifest.json') | Should -BeFalse
        }
        finally { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'requires hook consent during legacy migration and leaves the scaffold unchanged when declined' {
        $target = New-LegacyMigrationProject
        try {
            $hook = Join-Path $target '.github/hooks/session-start.json'
            New-Item -ItemType Directory -Path (Split-Path -Parent $hook) -Force | Out-Null
            Set-Content -LiteralPath $hook -Value '{"legacy":true}' -NoNewline
            $before = Get-LegacyTreeDigest -Path $target

            $declined = Install-LegacyProject -Path $target
            $declined.exit_code | Should -Be 3
            $declined.errors -join ' ' | Should -Match 'hook|consent'
            Get-LegacyTreeDigest -Path $target | Should -Be $before
            Test-Path -LiteralPath (Join-Path $target '.ai-team/package-manifest.json') | Should -BeFalse

            $approved = Install-LegacyProject -Path $target -ApproveHooks
            $approved.exit_code | Should -Be 0 -Because ($approved.errors -join '; ')
        }
        finally { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'rolls back a failed legacy migration and restores every prior file' {
        $target = New-LegacyMigrationProject
        try {
            New-Item -ItemType Directory -Path (Join-Path $target '.ai-team') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $target '.ai-team/TECH_LEAD.prompt.md') -Value '# legacy content' -NoNewline
            $before = Get-LegacyTreeDigest -Path $target
            $global:LegacyMigrationPath = $target
            $global:LegacyMigrationFailurePoint = 'after-intent:3'
            {
                InModuleScope AITeam {
                    $plan = New-AITeamDeploymentPlan -Path $global:LegacyMigrationPath -PackageRoot $global:LegacyMigrationPackageRoot -ApproveHooks
                    Invoke-AITeamDeploymentPlan -Plan $plan -ApproveHooks -FailurePoint $global:LegacyMigrationFailurePoint
                }
            } | Should -Throw -ExpectedMessage '*Injected deployment failure*'
            Get-LegacyTreeDigest -Path $target | Should -Be $before
            Test-Path -LiteralPath (Join-Path $target '.ai-team/package-manifest.json') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $target '.ai-team/runtime/deployments/install-state.json') | Should -BeFalse
        }
        finally { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
