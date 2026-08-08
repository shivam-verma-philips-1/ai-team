Describe 'One-release compatibility shims' {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
        $setupScript = Join-Path $repoRoot 'setup-ai-team.ps1'
        $installScript = Join-Path $repoRoot 'install-ai-team-command.ps1'
        Get-Module AITeam | Remove-Module -Force -ErrorAction SilentlyContinue
        Import-Module (Join-Path $repoRoot 'powershell/AITeam/AITeam.psd1') -Force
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

    It 'does not execute an unsigned adjacent module from a copied shim package' {
        foreach ($sourceShim in @($setupScript, $installScript)) {
            $caseRoot = Join-Path ([IO.Path]::GetTempPath()) "ai-team-unsigned-shim-$(New-Guid)"
            $moduleDir = Join-Path $caseRoot 'powershell/AITeam'
            $marker = Join-Path $caseRoot 'executed.txt'
            New-Item -ItemType Directory -Path $moduleDir -Force | Out-Null
            Copy-Item -LiteralPath $sourceShim -Destination (Join-Path $caseRoot ([IO.Path]::GetFileName($sourceShim)))
            @"
Set-Content -LiteralPath '$($marker.Replace("'", "''"))' -Value 'executed' -NoNewline
function Install-AITeamProject { [PSCustomObject]@{ operation='install'; success=`$true; healthy=`$true; exit_code=0; warnings=@(); errors=@() } }
function Update-AITeamModule { [PSCustomObject]@{ operation='self-update'; success=`$true; healthy=`$true; exit_code=0; warnings=@(); errors=@() } }
Export-ModuleMember -Function Install-AITeamProject,Update-AITeamModule
"@ | Set-Content -LiteralPath (Join-Path $moduleDir 'AITeam.psm1') -Encoding utf8
            New-ModuleManifest -Path (Join-Path $moduleDir 'AITeam.psd1') -RootModule 'AITeam.psm1' -ModuleVersion '5.2.0'
            $oldModulePath = $env:PSModulePath
            try {
                $env:PSModulePath = Join-Path $caseRoot 'empty-module-path'
                if ([IO.Path]::GetFileName($sourceShim) -eq 'setup-ai-team.ps1') {
                    & pwsh -NoProfile -File (Join-Path $caseRoot 'setup-ai-team.ps1') -TargetProjectPath $caseRoot -ApproveHooks 2>$null | Out-Null
                }
                else { & pwsh -NoProfile -File (Join-Path $caseRoot 'install-ai-team-command.ps1') 2>$null | Out-Null }
                Test-Path -LiteralPath $marker | Should -BeFalse
            }
            finally {
                $env:PSModulePath = $oldModulePath
                Remove-Item -LiteralPath $caseRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    It 'loads the exact module from a protected provenance record' {
        $caseRoot = Join-Path ([IO.Path]::GetTempPath()) "ai-team-protected-shim-$(New-Guid)"
        $moduleRoot = Join-Path $caseRoot 'modules'
        $destination = Join-Path $moduleRoot 'AITeam/5.2.0'
        $target = Join-Path $caseRoot 'non-git-target'
        $oldModulePath = $env:PSModulePath
        try {
            New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $repoRoot 'powershell/AITeam') -Destination $destination -Recurse
            $global:AITeamSetupProvenanceDestination = $destination
            $global:AITeamSetupProvenanceManifest = Get-Content -LiteralPath (Join-Path $repoRoot 'ai-team/package-manifest.json') -Raw | ConvertFrom-Json -Depth 64
            InModuleScope AITeam {
                Write-AITeamModuleProvenance -Destination $global:AITeamSetupProvenanceDestination -Version '5.2.0' -TrustedPackageManifest $global:AITeamSetupProvenanceManifest -SourceRef 'refs/tags/v5.2.0'
            }
            Copy-Item -LiteralPath $setupScript -Destination (Join-Path $caseRoot 'setup-ai-team.ps1')
            New-Item -ItemType Directory -Path $target | Out-Null
            $env:PSModulePath = $moduleRoot

            $output = & pwsh -NoProfile -File (Join-Path $caseRoot 'setup-ai-team.ps1') -TargetProjectPath $target -ApproveHooks 2>$null
            ($output | ConvertFrom-Json).operation | Should -Be 'install'
        }
        finally {
            $env:PSModulePath = $oldModulePath
            Remove-Variable AITeamSetupProvenanceDestination,AITeamSetupProvenanceManifest -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $caseRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
