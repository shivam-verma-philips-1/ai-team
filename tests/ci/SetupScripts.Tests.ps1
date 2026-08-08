Describe 'One-release compatibility shims' {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
        $setupScript = Join-Path $repoRoot '.ai-team/setup-ai-team.ps1'
        $installScript = Join-Path $repoRoot '.ai-team/install-ai-team-command.ps1'
        Get-Module AITeam | Remove-Module -Force -ErrorAction SilentlyContinue
        Import-Module (Join-Path $repoRoot '.ai-team/powershell/AITeam/AITeam.psd1') -Force

        function New-ShimReleaseFixture {
            param([Parameter(Mandatory)][string]$Version)
            $root = Join-Path ([IO.Path]::GetTempPath()) "ai-team-shim-release-$(New-Guid)"
            $package = Join-Path $root 'package'
            New-Item -ItemType Directory -Path $package -Force | Out-Null
            foreach ($relative in @(Get-AITeamManagedFileInventory -PackageRoot $repoRoot -IncludeSeedAssets)) {
                $source = Join-Path $repoRoot $relative
                $target = Join-Path $package $relative
                New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
                Copy-Item -LiteralPath $source -Destination $target
            }
            $moduleScript = Join-Path $package '.ai-team/powershell/AITeam/AITeam.psm1'
            $moduleText = Get-Content -LiteralPath $moduleScript -Raw
            $moduleText = $moduleText -replace '\$script:PackageVersion = ''6\.0\.0''', "`$script:PackageVersion = '$Version'"
            $moduleText = "if (`$env:AITeamShimEventLog) { Add-Content -LiteralPath `$env:AITeamShimEventLog -Value 'module-import' }`n$moduleText"
            [IO.File]::WriteAllText($moduleScript, $moduleText, [Text.UTF8Encoding]::new($false))
            $moduleManifest = Join-Path $package '.ai-team/powershell/AITeam/AITeam.psd1'
            $manifestText = (Get-Content -LiteralPath $moduleManifest -Raw) -replace "ModuleVersion\s*=\s*'6\.0\.0'", "ModuleVersion     = '$Version'"
            [IO.File]::WriteAllText($moduleManifest, $manifestText, [Text.UTF8Encoding]::new($false))
            New-Item -ItemType Directory -Path (Join-Path $package '.ai-team') -Force | Out-Null
            $manifest = New-AITeamPackageManifest -PackageRoot $package -PackageVersion $Version
            [IO.File]::WriteAllText((Join-Path $package '.ai-team/package-manifest.json'), ($manifest | ConvertTo-Json -Depth 64), [Text.UTF8Encoding]::new($false))
            $archive = Join-Path $root "ai-team-$Version.zip"
            Compress-Archive -Path @((Get-ChildItem -LiteralPath $package -Force).FullName) -DestinationPath $archive -CompressionLevel Fastest
            $bundle = Join-Path $root "ai-team-$Version.intoto.jsonl"
            Set-Content -LiteralPath $bundle -Value '{"verified":"test-boundary"}' -NoNewline
            return [PSCustomObject]@{ root=$root; archive=$archive; bundle=$bundle }
        }

        function New-FakeGhScript {
            param([Parameter(Mandatory)][string]$Root)
            $path = Join-Path $Root 'fake-gh.ps1'
            @'
$arguments = @($args)
if ($env:AITeamShimEventLog) { Add-Content -LiteralPath $env:AITeamShimEventLog -Value ("gh " + ($arguments -join ' ')) }
if ($arguments[0] -eq '--version') { 'gh version 2.96.0'; exit 0 }
if ($arguments[0] -eq 'release' -and $arguments[1] -eq 'view') {
    [pscustomobject]@{ tagName="v$env:AITeamShimReleaseVersion"; isDraft=$false; isPrerelease=$false } | ConvertTo-Json -Compress
    exit 0
}
if ($arguments[0] -eq 'release' -and $arguments[1] -eq 'download') {
    $directory = $arguments[[Array]::IndexOf($arguments, '--dir') + 1]
    Copy-Item -LiteralPath $env:AITeamShimArtifact -Destination (Join-Path $directory "ai-team-$env:AITeamShimReleaseVersion.zip")
    Copy-Item -LiteralPath $env:AITeamShimBundle -Destination (Join-Path $directory "ai-team-$env:AITeamShimReleaseVersion.intoto.jsonl")
    exit 0
}
if ($arguments[0] -eq 'attestation' -and $arguments[1] -eq 'verify') {
    $expected = @(
        @('--repo','shivam-verma-philips-1/ai-team'),
        @('--signer-workflow','shivam-verma-philips-1/ai-team/.github/workflows/ai-team-release.yml'),
        @('--source-ref',"refs/tags/v$env:AITeamShimReleaseVersion")
    )
    foreach ($pair in $expected) {
        $index = [Array]::IndexOf($arguments, $pair[0])
        if ($index -lt 0 -or $arguments[$index + 1] -ne $pair[1]) { exit 9 }
    }
    if ([Array]::IndexOf($arguments, '--bundle') -lt 0) { exit 9 }
    'verified'
    exit 0
}
exit 8
'@ | Set-Content -LiteralPath $path -Encoding utf8
            return $path
        }

        function Invoke-ShimInstallerProcess {
            param([Parameter(Mandatory)][string]$ModulePath,[Parameter(Mandatory)][object]$Fixture,[Parameter(Mandatory)][string]$Version,[switch]$OmitVersion,[switch]$WhatIf)
            $eventLog = Join-Path $Fixture.root 'events.log'
            $fakeGh = New-FakeGhScript -Root $Fixture.root
            $oldModulePath = $env:PSModulePath
            try {
                $env:PSModulePath = $ModulePath
                $env:AITeamShimArtifact = $Fixture.archive
                $env:AITeamShimBundle = $Fixture.bundle
                $env:AITeamShimReleaseVersion = $Version
                $env:AITeamShimEventLog = $eventLog
                $escapedGh = $fakeGh.Replace("'", "''")
                $escapedInstaller = $installScript.Replace("'", "''")
                $versionArgument = if ($OmitVersion) { '' } else { " -Version '$Version'" }
                $whatIfArgument = if ($WhatIf) { ' -WhatIf' } else { '' }
                $command = "function global:gh { & '$escapedGh' @args }; & '$escapedInstaller'$versionArgument$whatIfArgument; exit `$LASTEXITCODE"
                $output = @(& pwsh -NoLogo -NoProfile -Command $command 2>&1)
                $exitCode = $LASTEXITCODE
                return [PSCustomObject]@{ exit_code=$exitCode; output=$output; events=if(Test-Path $eventLog){@(Get-Content $eventLog)}else{@()} }
            }
            finally {
                $env:PSModulePath = $oldModulePath
                Remove-Item Env:AITeamShimArtifact,Env:AITeamShimBundle,Env:AITeamShimReleaseVersion,Env:AITeamShimEventLog -ErrorAction SilentlyContinue
            }
        }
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
            $content | Should -Match "RequiredModuleVersion\s*=\s*'6\.0\.0'"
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
            $moduleDir = Join-Path $caseRoot '.ai-team/powershell/AITeam'
            $marker = Join-Path $caseRoot 'executed.txt'
            New-Item -ItemType Directory -Path $moduleDir -Force | Out-Null
            Copy-Item -LiteralPath $sourceShim -Destination (Join-Path $caseRoot ([IO.Path]::GetFileName($sourceShim)))
            @"
Set-Content -LiteralPath '$($marker.Replace("'", "''"))' -Value 'executed' -NoNewline
function Install-AITeamProject { [PSCustomObject]@{ operation='install'; success=`$true; healthy=`$true; exit_code=0; warnings=@(); errors=@() } }
function Update-AITeamModule { [PSCustomObject]@{ operation='self-update'; success=`$true; healthy=`$true; exit_code=0; warnings=@(); errors=@() } }
Export-ModuleMember -Function Install-AITeamProject,Update-AITeamModule
"@ | Set-Content -LiteralPath (Join-Path $moduleDir 'AITeam.psm1') -Encoding utf8
            New-ModuleManifest -Path (Join-Path $moduleDir 'AITeam.psd1') -RootModule 'AITeam.psm1' -ModuleVersion '6.0.0'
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
        $destination = Join-Path $moduleRoot 'AITeam/6.0.0'
        $target = Join-Path $caseRoot 'non-git-target'
        $oldModulePath = $env:PSModulePath
        try {
            New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $repoRoot '.ai-team/powershell/AITeam') -Destination $destination -Recurse
            $global:AITeamSetupProvenanceDestination = $destination
            $global:AITeamSetupProvenanceManifest = Get-Content -LiteralPath (Join-Path $repoRoot '.ai-team/package-manifest.json') -Raw | ConvertFrom-Json -Depth 64
            InModuleScope AITeam {
                Write-AITeamModuleProvenance -Destination $global:AITeamSetupProvenanceDestination -Version '6.0.0' -TrustedPackageManifest $global:AITeamSetupProvenanceManifest -SourceRef 'refs/tags/v6.0.0'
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

    It 'fresh-bootstraps only after exact release attestation verification' {
        $fixture = New-ShimReleaseFixture -Version '6.0.0'
        $emptyModulePath = Join-Path $fixture.root 'empty-modules'
        New-Item -ItemType Directory -Path $emptyModulePath | Out-Null
        try {
            $process = Invoke-ShimInstallerProcess -ModulePath $emptyModulePath -Fixture $fixture -Version '6.0.0' -WhatIf
            $process.exit_code | Should -Be 2 -Because (($process.output -join "`n") + "`nEVENTS:`n" + ($process.events -join "`n"))
            $result = ($process.output -join "`n") | ConvertFrom-Json
            $result.operation | Should -Be 'self-update'
            $attestationIndex = [Array]::FindIndex([string[]]$process.events, [Predicate[string]]{ param($line) $line -match '^gh attestation verify ' })
            $importIndex = [Array]::IndexOf([string[]]$process.events, 'module-import')
            $attestationIndex | Should -BeGreaterOrEqual 0
            $importIndex | Should -BeGreaterThan $attestationIndex
        }
        finally { Remove-Item -LiteralPath $fixture.root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'uses an existing provenanced module to preview a newer exact update' {
        $fixture = New-ShimReleaseFixture -Version '6.0.1'
        $moduleRoot = Join-Path $fixture.root 'modules'
        $destination = Join-Path $moduleRoot 'AITeam/6.0.0'
        try {
            New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $repoRoot '.ai-team/powershell/AITeam') -Destination $destination -Recurse
            $global:AITeamSetupProvenanceDestination = $destination
            $global:AITeamSetupProvenanceManifest = Get-Content -LiteralPath (Join-Path $repoRoot '.ai-team/package-manifest.json') -Raw | ConvertFrom-Json -Depth 64
            InModuleScope AITeam {
                Write-AITeamModuleProvenance -Destination $global:AITeamSetupProvenanceDestination -Version '6.0.0' -TrustedPackageManifest $global:AITeamSetupProvenanceManifest -SourceRef 'refs/tags/v6.0.0'
            }

            $process = Invoke-ShimInstallerProcess -ModulePath $moduleRoot -Fixture $fixture -Version '6.0.1' -WhatIf
            $process.exit_code | Should -Be 2 -Because (($process.output -join "`n") + "`nEVENTS:`n" + ($process.events -join "`n"))
            $result = ($process.output -join "`n") | ConvertFrom-Json
            $result.version | Should -Be '6.0.1'
            @($process.events | Where-Object { $_ -match '^gh attestation verify ' }).Count | Should -Be 1
        }
        finally {
            Remove-Variable AITeamSetupProvenanceDestination,AITeamSetupProvenanceManifest -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $fixture.root -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'treats an existing provenanced requested version as a remote-free no-op' {
        $fixture = New-ShimReleaseFixture -Version '6.0.0'
        $moduleRoot = Join-Path $fixture.root 'modules'
        $destination = Join-Path $moduleRoot 'AITeam/6.0.0'
        try {
            New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $repoRoot '.ai-team/powershell/AITeam') -Destination $destination -Recurse
            $global:AITeamSetupProvenanceDestination = $destination
            $global:AITeamSetupProvenanceManifest = Get-Content -LiteralPath (Join-Path $repoRoot '.ai-team/package-manifest.json') -Raw | ConvertFrom-Json -Depth 64
            InModuleScope AITeam {
                Write-AITeamModuleProvenance -Destination $global:AITeamSetupProvenanceDestination -Version '6.0.0' -TrustedPackageManifest $global:AITeamSetupProvenanceManifest -SourceRef 'refs/tags/v6.0.0'
            }

            $process = Invoke-ShimInstallerProcess -ModulePath $moduleRoot -Fixture $fixture -Version '6.0.0'
            $process.exit_code | Should -Be 0
            $result = ($process.output -join "`n") | ConvertFrom-Json
            $result.applied | Should -BeFalse
            @($process.events | Where-Object { $_ -match '^gh ' }).Count | Should -Be 0
        }
        finally {
            Remove-Variable AITeamSetupProvenanceDestination,AITeamSetupProvenanceManifest -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $fixture.root -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'resolves latest and safely no-ops a no-version rerun at the installed version' {
        $fixture = New-ShimReleaseFixture -Version '6.0.0'
        $moduleRoot = Join-Path $fixture.root 'modules'
        $destination = Join-Path $moduleRoot 'AITeam/6.0.0'
        try {
            New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $repoRoot '.ai-team/powershell/AITeam') -Destination $destination -Recurse
            $global:AITeamSetupProvenanceDestination = $destination
            $global:AITeamSetupProvenanceManifest = Get-Content -LiteralPath (Join-Path $repoRoot '.ai-team/package-manifest.json') -Raw | ConvertFrom-Json -Depth 64
            InModuleScope AITeam {
                Write-AITeamModuleProvenance -Destination $global:AITeamSetupProvenanceDestination -Version '6.0.0' -TrustedPackageManifest $global:AITeamSetupProvenanceManifest -SourceRef 'refs/tags/v6.0.0'
            }

            $process = Invoke-ShimInstallerProcess -ModulePath $moduleRoot -Fixture $fixture -Version '6.0.0' -OmitVersion -WhatIf
            $process.exit_code | Should -Be 0 -Because (($process.output -join "`n") + "`nEVENTS:`n" + ($process.events -join "`n"))
            $result = ($process.output -join "`n") | ConvertFrom-Json
            $result.version | Should -Be '6.0.0'
            $result.applied | Should -BeFalse
            @($process.events | Where-Object { $_ -match '^gh release view --repo ' }).Count | Should -Be 1
            @($process.events | Where-Object { $_ -match '^gh (release download|attestation verify) ' }).Count | Should -Be 0
            @($process.events | Where-Object { $_ -eq 'module-import' }).Count | Should -Be 0
        }
        finally {
            Remove-Variable AITeamSetupProvenanceDestination,AITeamSetupProvenanceManifest -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $fixture.root -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
