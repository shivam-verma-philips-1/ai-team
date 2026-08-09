Describe 'AI Team deployment security review regressions' {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
        $moduleManifest = Join-Path $repoRoot '.ai-team/powershell/AITeam/AITeam.psd1'
        Get-Module AITeam | Remove-Module -Force -ErrorAction SilentlyContinue
        Import-Module $moduleManifest -Force
        Mock -ModuleName AITeam Test-AITeamRecoveryReleaseProof {
            param($ArtifactPath,$BundlePath,$ManifestPath,$Version,$SourceRef,$ArtifactHash,$BundleHash,$ManifestHash)
            [PSCustomObject]@{ manifest=(Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json -Depth 64);authorized_paths=@() }
        }

        function New-SecurityTestProject {
            $path = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-security-$(New-Guid)"
            New-Item -ItemType Directory -Path $path -Force | Out-Null
            & git -C $path init --quiet
            return $path
        }

        function Invoke-TrustedTestInstall {
            param([string]$Path, [string]$PackageRoot = $repoRoot, [switch]$ApproveHooks, [string]$FailurePoint, [scriptblock]$BeforeCommit)
            $global:AITeamSecurityPath = $Path
            $global:AITeamSecurityPackage = $PackageRoot
            $global:AITeamSecurityApprove = $ApproveHooks.IsPresent
            $global:AITeamSecurityFailurePoint = $FailurePoint
            $global:AITeamSecurityBeforeCommit = $BeforeCommit
            return InModuleScope AITeam {
                Invoke-AITeamTrustedTestInstall -Path $global:AITeamSecurityPath -PackageRoot $global:AITeamSecurityPackage -ApproveHooks:$global:AITeamSecurityApprove -FailurePoint $global:AITeamSecurityFailurePoint -BeforeCommit $global:AITeamSecurityBeforeCommit
            }
        }

        function Get-TreeDigest {
            param([string]$Path)
            return (@(Get-ChildItem $Path -File -Recurse -Force | Where-Object FullName -NotMatch '[\\/]\.git[\\/]' | ForEach-Object {
                $relative = [IO.Path]::GetRelativePath($Path, $_.FullName).Replace('\', '/')
                "$relative=$((Get-FileHash $_.FullName -Algorithm SHA256).Hash)"
            } | Sort-Object) -join "`n")
        }

        function New-ModifiedTestPackage {
            param([scriptblock]$Mutation)
            $root = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-package-$(New-Guid)"
            New-Item -ItemType Directory -Path $root -Force | Out-Null
            foreach ($relative in @(Get-AITeamManagedFileInventory -PackageRoot $repoRoot -IncludeSeedAssets)) {
                $source = Join-Path $repoRoot $relative
                $target = Join-Path $root $relative
                New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
                Copy-Item -LiteralPath $source -Destination $target
            }
            New-Item -ItemType Directory -Path (Join-Path $root '.ai-team') -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $repoRoot '.ai-team/package-manifest.json') -Destination (Join-Path $root '.ai-team/package-manifest.json')
            & $Mutation $root
            $manifest = New-AITeamPackageManifest -PackageRoot $root -PackageVersion '5.2.0'
            $manifest | ConvertTo-Json -Depth 64 | Set-Content -LiteralPath (Join-Path $root '.ai-team/package-manifest.json') -Encoding utf8
            return $root
        }

        function New-SecurityTransactionArtifacts {
            param(
                [Parameter(Mandatory)][object]$Paths,
                [Parameter(Mandatory)][string]$TargetPath,
                [Parameter(Mandatory)][string]$TransactionId,
                [Parameter(Mandatory)][datetime]$TimestampUtc
            )
            $global:AITeamSecurityTransactionPaths = $Paths
            $global:AITeamSecurityTransactionTarget = $TargetPath
            $global:AITeamSecurityTransactionId = $TransactionId
            $global:AITeamSecurityTransactionTimestamp = $TimestampUtc
            try {
                return InModuleScope AITeam {
                    $proofPaths = Get-AITeamTransactionProofPaths -Paths $global:AITeamSecurityTransactionPaths -TransactionId $global:AITeamSecurityTransactionId
                    Write-AITeamAtomicBytes -Paths $global:AITeamSecurityTransactionPaths -Path $proofPaths.artifact_path -Bytes ([Text.UTF8Encoding]::new($false).GetBytes('artifact'))
                    Write-AITeamAtomicBytes -Paths $global:AITeamSecurityTransactionPaths -Path $proofPaths.bundle_path -Bytes ([Text.UTF8Encoding]::new($false).GetBytes('bundle'))
                    Write-AITeamAtomicBytes -Paths $global:AITeamSecurityTransactionPaths -Path $proofPaths.manifest_path -Bytes ([Text.UTF8Encoding]::new($false).GetBytes('manifest'))
                    $authorizationPath = Join-Path $global:AITeamSecurityTransactionPaths.metadata_root "transaction-$($global:AITeamSecurityTransactionId).authorization.json"
                    $authorizedPaths = @('AGENTS.md')
                    $authorization = [ordered]@{
                        schema_version=3;transaction_id=$global:AITeamSecurityTransactionId;target_path=$global:AITeamSecurityTransactionTarget
                        release_version='5.2.0';source_ref='refs/tags/v5.2.0'
                        artifact_path=$proofPaths.artifact_path;bundle_path=$proofPaths.bundle_path;manifest_path=$proofPaths.manifest_path
                        artifact_hash=(Get-AITeamRawHash $proofPaths.artifact_path);bundle_hash=(Get-AITeamRawHash $proofPaths.bundle_path);manifest_hash=(Get-AITeamRawHash $proofPaths.manifest_path)
                        authorized_paths=$authorizedPaths;authorized_paths_hash=(Get-AITeamAuthorizedPathsHash -Paths $authorizedPaths);entries=@()
                    }
                    Write-AITeamAtomicJson -Paths $global:AITeamSecurityTransactionPaths -Path $authorizationPath -Value $authorization
                    foreach ($path in @($proofPaths.artifact_path,$proofPaths.bundle_path,$proofPaths.manifest_path,$authorizationPath)) {
                        [IO.File]::SetLastWriteTimeUtc($path,$global:AITeamSecurityTransactionTimestamp)
                    }
                    [PSCustomObject]@{ transaction_id=$global:AITeamSecurityTransactionId;authorization_path=$authorizationPath;authorization_hash=(Get-AITeamRawHash $authorizationPath);proof_paths=$proofPaths }
                }
            }
            finally {
                Remove-Variable AITeamSecurityTransactionPaths,AITeamSecurityTransactionTarget,AITeamSecurityTransactionId,AITeamSecurityTransactionTimestamp -Scope Global -ErrorAction SilentlyContinue
            }
        }
    }

    AfterEach {
        Remove-Variable AITeamSecurityPath,AITeamSecurityPackage,AITeamSecurityApprove,AITeamSecurityFailurePoint,AITeamSecurityBeforeCommit -Scope Global -ErrorAction SilentlyContinue
    }

    It 'never trusts forged project install-state hashes for overwrite or health' {
        $target = New-SecurityTestProject
        try {
            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 0
            $managed = Join-Path $target '.ai-team/WORKFLOW.yaml'
            Add-Content -LiteralPath $managed -Value "`nowner modification"
            $forgedHash = Get-AITeamCanonicalHash -Path $managed
            [ordered]@{
                schema_version = 1
                installed_version = '999.0.0'
                last_verified_managed_hashes = [ordered]@{ '.ai-team/WORKFLOW.yaml' = $forgedHash }
                managed_block_hashes = [ordered]@{}
            } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $target '.ai-team/runtime/deployments/install-state.json') -Encoding utf8
            $before = [IO.File]::ReadAllBytes($managed)

            $result = Invoke-TrustedTestInstall -Path $target -ApproveHooks
            $result.exit_code | Should -Be 3
            [Convert]::ToBase64String([IO.File]::ReadAllBytes($managed)) | Should -Be ([Convert]::ToBase64String($before))
            (Get-AITeamStatus -Path $target).healthy | Should -BeFalse
        }
        finally { Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'rejects a forged stale journal that attempts to delete owner.txt' {
        $target = New-SecurityTestProject
        try {
            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 0
            $owner = Join-Path $target 'owner.txt'
            Set-Content $owner -Value 'project owner' -NoNewline
            $global:AITeamSecurityPath = $target
            $paths = InModuleScope AITeam { Get-AITeamDeploymentPaths -Path $global:AITeamSecurityPath }
            $transactionId = 'a' * 32
            $authorizationPath = Join-Path $paths.metadata_root "transaction-$transactionId.authorization.json"
            $forgedEntry = [ordered]@{ relative_path='owner.txt'; existed=$false; prior_hash=$null; intended_hash=(Get-FileHash $owner -Algorithm SHA256).Hash }
            [ordered]@{ schema_version=1; transaction_id=$transactionId; target_path=$target; entries=@($forgedEntry) } |
                ConvertTo-Json -Depth 12 | Set-Content $authorizationPath -NoNewline
            $authorizationHash = (Get-FileHash $authorizationPath -Algorithm SHA256).Hash
            [ordered]@{ schema_version=2; process_id=2147483647; started_at_utc='2000-01-01T00:00:00Z'; transaction_id=$transactionId; authorization_path=$authorizationPath; authorization_hash=$authorizationHash; simulated_crash=$true } |
                ConvertTo-Json -Depth 12 | Set-Content $paths.lock_path -NoNewline
            [ordered]@{
                schema_version = 2; transaction_id = $transactionId; target_path = $target; state = 'applying'
                backup_path = (Join-Path $paths.backup_root $transactionId)
                entries = @([ordered]@{ relative_path='owner.txt'; existed=$false; prior_hash=$null; intended_hash=(Get-FileHash $owner -Algorithm SHA256).Hash; backup_hash=$null; state='applied'; operation_index=0 })
            } | ConvertTo-Json -Depth 12 | Set-Content $paths.journal_path -NoNewline

            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Not -Be 0
            Get-Content $owner -Raw | Should -Be 'project owner'
        }
        finally { Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'rejects a forged current-schema recovery inventory for every protected owner prefix' {
        $target = New-SecurityTestProject
        try {
            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 0
            $protectedPaths = @(
                '.ai-team/architecture/owner.txt'
                '.ai-team/runbooks/owner.md'
                '.ai-team/runtime/context/project/meta.yaml'
                '.ai-team/runtime/work/plan/ledger.json'
                '.ai-team/runtime/overrides/owner.md'
                '.ai-team/runtime/policies/owner.md'
                '.ai-team/runtime/templates/owner.md'
                '.github/hooks/owner.json'
                '.ai-team/powershell/AITeam/owner.ps1'
            )
            $before = @{}
            foreach ($relative in $protectedPaths) {
                $path = Join-Path $target $relative
                New-Item -ItemType Directory -Path (Split-Path -Parent $path) -Force | Out-Null
                [IO.File]::WriteAllText($path, "owner:$relative", [Text.UTF8Encoding]::new($false))
                $before[$relative] = [Convert]::ToBase64String([IO.File]::ReadAllBytes($path))
            }

            $global:AITeamSecurityPath = $target
            $paths = InModuleScope AITeam { Get-AITeamDeploymentPaths -Path $global:AITeamSecurityPath }
            $transactionId = 'b' * 32
            $authorizationPath = Join-Path $paths.metadata_root "transaction-$transactionId.authorization.json"
            $authorizationEntries = @($protectedPaths | ForEach-Object {
                $path = Join-Path $target $_
                [ordered]@{ relative_path=$_; existed=$false; prior_hash=$null; intended_hash=(Get-FileHash $path -Algorithm SHA256).Hash }
            })
            $journalEntries = for ($index = 0; $index -lt $authorizationEntries.Count; $index++) {
                $entry = $authorizationEntries[$index]
                [ordered]@{ relative_path=$entry.relative_path; existed=$false; prior_hash=$null; intended_hash=$entry.intended_hash; backup_hash=$null; state='applied'; operation_index=$index }
            }
            $global:AITeamSecurityPaths = $paths
            $global:AITeamSecurityAuthorizationPath = $authorizationPath
            $global:AITeamSecurityProofPaths = InModuleScope AITeam { Get-AITeamTransactionProofPaths -Paths $global:AITeamSecurityPaths -TransactionId ('b' * 32) }
            $global:AITeamSecurityProofBytes = [IO.File]::ReadAllBytes((Join-Path $repoRoot '.ai-team/package-manifest.json'))
            InModuleScope AITeam {
                Write-AITeamAtomicBytes -Paths $global:AITeamSecurityPaths -Path $global:AITeamSecurityProofPaths.artifact_path -Bytes $global:AITeamSecurityProofBytes
                Write-AITeamAtomicBytes -Paths $global:AITeamSecurityPaths -Path $global:AITeamSecurityProofPaths.bundle_path -Bytes $global:AITeamSecurityProofBytes
                Write-AITeamAtomicBytes -Paths $global:AITeamSecurityPaths -Path $global:AITeamSecurityProofPaths.manifest_path -Bytes $global:AITeamSecurityProofBytes
            }
            $global:AITeamSecurityAuthorization = [ordered]@{
                schema_version=3; transaction_id=$transactionId; target_path=$target
                release_version='5.2.0';source_ref='refs/tags/v5.2.0'
                artifact_path=$global:AITeamSecurityProofPaths.artifact_path;bundle_path=$global:AITeamSecurityProofPaths.bundle_path;manifest_path=$global:AITeamSecurityProofPaths.manifest_path
                artifact_hash=(Get-FileHash $global:AITeamSecurityProofPaths.artifact_path -Algorithm SHA256).Hash
                bundle_hash=(Get-FileHash $global:AITeamSecurityProofPaths.bundle_path -Algorithm SHA256).Hash
                manifest_hash=(Get-FileHash $global:AITeamSecurityProofPaths.manifest_path -Algorithm SHA256).Hash
                authorized_paths=@($protectedPaths)
                authorized_paths_hash=''
                entries=$authorizationEntries
            }
            # The hash above needs the completed object, so calculate it independently from the same forged inventory.
            $global:AITeamSecurityAuthorization.authorized_paths_hash = InModuleScope AITeam { Get-AITeamAuthorizedPathsHash -Paths $global:AITeamSecurityAuthorization.authorized_paths }
            $global:AITeamSecurityJournal = [ordered]@{
                schema_version=4; transaction_id=$transactionId; target_path=$target; state='applying'
                backup_path=(Join-Path $paths.backup_root $transactionId)
                release_version='5.2.0';source_ref='refs/tags/v5.2.0'
                artifact_hash=$global:AITeamSecurityAuthorization.artifact_hash;bundle_hash=$global:AITeamSecurityAuthorization.bundle_hash;manifest_hash=$global:AITeamSecurityAuthorization.manifest_hash
                authorized_paths_hash=$global:AITeamSecurityAuthorization.authorized_paths_hash
                entries=@($journalEntries)
            }
            InModuleScope AITeam {
                Write-AITeamAtomicJson -Paths $global:AITeamSecurityPaths -Path $global:AITeamSecurityAuthorizationPath -Value $global:AITeamSecurityAuthorization
                $lock = [ordered]@{
                    schema_version=3; process_id=2147483647; started_at_utc='2000-01-01T00:00:00Z'
                    transaction_id=$global:AITeamSecurityAuthorization.transaction_id
                    authorization_path=$global:AITeamSecurityAuthorizationPath
                    authorization_hash=(Get-AITeamRawHash $global:AITeamSecurityAuthorizationPath)
                    simulated_crash=$true
                }
                Write-AITeamAtomicJson -Paths $global:AITeamSecurityPaths -Path $global:AITeamSecurityPaths.lock_path -Value $lock
                Write-AITeamAtomicJson -Paths $global:AITeamSecurityPaths -Path $global:AITeamSecurityPaths.journal_path -Value $global:AITeamSecurityJournal
            }

            $result = Invoke-TrustedTestInstall -Path $target -ApproveHooks
            $result.exit_code | Should -Be 3
            $result.errors -join ' ' | Should -Match 'recovery|inventory|proof|protected|unauthorized'
            foreach ($relative in $protectedPaths) {
                [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $target $relative))) | Should -Be $before[$relative]
            }
        }
        finally {
            Remove-Variable AITeamSecurityPaths,AITeamSecurityAuthorizationPath,AITeamSecurityProofPaths,AITeamSecurityProofBytes,AITeamSecurityAuthorization,AITeamSecurityJournal -Scope Global -ErrorAction SilentlyContinue
            Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'never deletes protected gate state through a current-schema recovery journal' {
        $target = New-SecurityTestProject
        try {
            $initial = Invoke-TrustedTestInstall -Path $target -ApproveHooks
            $initial.exit_code | Should -Be 0 -Because ($initial.errors -join '; ')
            $protectedPaths = @(
                '.ai-team/runtime/plan-gate-state.json'
                '.ai-team/runtime/delivery-gate-state.json'
            )
            $before = @{}
            foreach ($relative in $protectedPaths) {
                $path = Join-Path $target $relative
                [IO.File]::WriteAllText($path, "owner:$relative", [Text.UTF8Encoding]::new($false))
                $before[$relative] = [Convert]::ToBase64String([IO.File]::ReadAllBytes($path))
            }

            $global:AITeamSecurityPath = $target
            $global:AITeamSecurityManifest = Get-Content -LiteralPath (Join-Path $repoRoot '.ai-team/package-manifest.json') -Raw | ConvertFrom-Json -Depth 64
            $paths = InModuleScope AITeam { Get-AITeamDeploymentPaths -Path $global:AITeamSecurityPath }
            $transactionId = 'c' * 32
            $authorizationPath = Join-Path $paths.metadata_root "transaction-$transactionId.authorization.json"
            $authorizationEntries = @($protectedPaths | ForEach-Object {
                $path = Join-Path $target $_
                [ordered]@{ relative_path=$_; existed=$false; prior_hash=$null; intended_hash=(Get-FileHash $path -Algorithm SHA256).Hash }
            })
            $journalEntries = for ($index = 0; $index -lt $authorizationEntries.Count; $index++) {
                $entry = $authorizationEntries[$index]
                [ordered]@{ relative_path=$entry.relative_path; existed=$false; prior_hash=$null; intended_hash=$entry.intended_hash; backup_hash=$null; state='applied'; operation_index=$index }
            }
            $global:AITeamSecurityPaths = $paths
            $global:AITeamSecurityAuthorizationPath = $authorizationPath
            $global:AITeamSecurityProofPaths = InModuleScope AITeam { Get-AITeamTransactionProofPaths -Paths $global:AITeamSecurityPaths -TransactionId ('c' * 32) }
            $global:AITeamSecurityProofBytes = [IO.File]::ReadAllBytes((Join-Path $repoRoot '.ai-team/package-manifest.json'))
            $global:AITeamSecurityAuthorizedPaths = InModuleScope AITeam { @(Get-AITeamVerifiedManifestAuthorizedPaths -Manifest $global:AITeamSecurityManifest) }
            InModuleScope AITeam {
                Write-AITeamAtomicBytes -Paths $global:AITeamSecurityPaths -Path $global:AITeamSecurityProofPaths.artifact_path -Bytes $global:AITeamSecurityProofBytes
                Write-AITeamAtomicBytes -Paths $global:AITeamSecurityPaths -Path $global:AITeamSecurityProofPaths.bundle_path -Bytes $global:AITeamSecurityProofBytes
                Write-AITeamAtomicBytes -Paths $global:AITeamSecurityPaths -Path $global:AITeamSecurityProofPaths.manifest_path -Bytes $global:AITeamSecurityProofBytes
            }
            $global:AITeamSecurityAuthorization = [ordered]@{
                schema_version=3; transaction_id=$transactionId; target_path=$target
                release_version='5.2.0';source_ref='refs/tags/v5.2.0'
                artifact_path=$global:AITeamSecurityProofPaths.artifact_path;bundle_path=$global:AITeamSecurityProofPaths.bundle_path;manifest_path=$global:AITeamSecurityProofPaths.manifest_path
                artifact_hash=(Get-FileHash $global:AITeamSecurityProofPaths.artifact_path -Algorithm SHA256).Hash
                bundle_hash=(Get-FileHash $global:AITeamSecurityProofPaths.bundle_path -Algorithm SHA256).Hash
                manifest_hash=(Get-FileHash $global:AITeamSecurityProofPaths.manifest_path -Algorithm SHA256).Hash
                authorized_paths=@($global:AITeamSecurityAuthorizedPaths)
                authorized_paths_hash=''
                entries=$authorizationEntries
            }
            $global:AITeamSecurityAuthorization.authorized_paths_hash = InModuleScope AITeam { Get-AITeamAuthorizedPathsHash -Paths $global:AITeamSecurityAuthorization.authorized_paths }
            $global:AITeamSecurityJournal = [ordered]@{
                schema_version=4; transaction_id=$transactionId; target_path=$target; state='applying'
                backup_path=(Join-Path $paths.backup_root $transactionId)
                release_version='5.2.0';source_ref='refs/tags/v5.2.0'
                artifact_hash=$global:AITeamSecurityAuthorization.artifact_hash;bundle_hash=$global:AITeamSecurityAuthorization.bundle_hash;manifest_hash=$global:AITeamSecurityAuthorization.manifest_hash
                authorized_paths_hash=$global:AITeamSecurityAuthorization.authorized_paths_hash
                entries=@($journalEntries)
            }
            InModuleScope AITeam {
                Write-AITeamAtomicJson -Paths $global:AITeamSecurityPaths -Path $global:AITeamSecurityAuthorizationPath -Value $global:AITeamSecurityAuthorization
                $lock = [ordered]@{
                    schema_version=3; process_id=2147483647; started_at_utc='2000-01-01T00:00:00Z'
                    transaction_id=$global:AITeamSecurityAuthorization.transaction_id
                    authorization_path=$global:AITeamSecurityAuthorizationPath
                    authorization_hash=(Get-AITeamRawHash $global:AITeamSecurityAuthorizationPath)
                    simulated_crash=$true
                }
                Write-AITeamAtomicJson -Paths $global:AITeamSecurityPaths -Path $global:AITeamSecurityPaths.lock_path -Value $lock
                Write-AITeamAtomicJson -Paths $global:AITeamSecurityPaths -Path $global:AITeamSecurityPaths.journal_path -Value $global:AITeamSecurityJournal
            }

            $result = Invoke-TrustedTestInstall -Path $target -ApproveHooks
            $result.exit_code | Should -Be 3
            $result.errors -join ' ' | Should -Match 'recovery|inventory|protected|unauthorized'
            foreach ($relative in $protectedPaths) {
                [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $target $relative))) | Should -Be $before[$relative]
            }
        }
        finally {
            Remove-Variable AITeamSecurityManifest,AITeamSecurityPaths,AITeamSecurityAuthorizationPath,AITeamSecurityProofPaths,AITeamSecurityProofBytes,AITeamSecurityAuthorizedPaths,AITeamSecurityAuthorization,AITeamSecurityJournal -Scope Global -ErrorAction SilentlyContinue
            Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'builds the fixed first-install rollback allowlist without a prior baseline' {
        $target = New-SecurityTestProject
        try {
            $global:AITeamSecurityPath = $target
            $allowed = InModuleScope AITeam {
                $paths = Get-AITeamDeploymentPaths -Path $global:AITeamSecurityPath
                Initialize-AITeamSecureDirectory -Path $paths.metadata_root
                Get-AITeamJournalAuthorizedPaths -Paths $paths
            }

            $allowed.Contains('AGENTS.md') | Should -BeTrue
            $allowed.Contains('.ai-team/WORKFLOW.yaml') | Should -BeTrue
            $allowed.Contains('owner.txt') | Should -BeFalse
        }
        finally { Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'rejects a structurally incomplete trusted baseline before using its inventory' {
        $target = New-SecurityTestProject
        try {
            $global:AITeamSecurityPath = $target
            InModuleScope AITeam {
                $paths = Get-AITeamDeploymentPaths -Path $global:AITeamSecurityPath
                Initialize-AITeamSecureDirectory -Path $paths.metadata_root
                Write-AITeamAtomicJson -Paths $paths -Path $paths.baseline_path -Value ([ordered]@{
                    schema_version = 1
                    target_path = $paths.target
                    package_version = '5.2.0'
                    manifest_hash = 'A' * 64
                })
            }

            {
                InModuleScope AITeam {
                    $paths = Get-AITeamDeploymentPaths -Path $global:AITeamSecurityPath
                    Get-AITeamAuthorizedBaseline -Paths $paths
                }
            } | Should -Throw -ExpectedMessage '*Trusted deployment baseline inventory is invalid*'
        }
        finally { Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'exposes no public offline SourcePath bypass' {
        (Get-Command Install-AITeamProject -Module AITeam).Parameters.Keys | Should -Not -Contain 'SourcePath'
        { Install-AITeamProject -Path . -SourcePath $repoRoot } | Should -Throw
        Get-Command Invoke-AITeamTrustedTestInstall -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It 'rejects torn journals and preserves concurrent edits across the rename crash window' {
        $target = New-SecurityTestProject
        try {
            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 0
            $global:AITeamSecurityPath = $target
            $paths = InModuleScope AITeam { Get-AITeamDeploymentPaths -Path $global:AITeamSecurityPath }
            '{"process_id":2147483647,"started_at_utc":"2000-01-01T00:00:00Z"}' | Set-Content $paths.lock_path -NoNewline
            '{"schema_version":2,' | Set-Content $paths.journal_path -NoNewline
            $owner = Join-Path $target 'owner.txt'; Set-Content $owner 'keep' -NoNewline
            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Not -Be 0
            Get-Content $owner -Raw | Should -Be 'keep'

            Remove-Item $paths.journal_path,$paths.lock_path -Force -ErrorAction SilentlyContinue
            $package = New-ModifiedTestPackage { param($root) Add-Content (Join-Path $root '.ai-team/README.md') "`nrelease change" }
            $failed = Invoke-TrustedTestInstall -Path $target -PackageRoot $package -ApproveHooks -FailurePoint 'after-rename:0'
            $failed.exit_code | Should -Not -Be 0
            Set-Content (Join-Path $target '.ai-team/README.md') 'concurrent owner edit' -NoNewline
            (Invoke-TrustedTestInstall -Path $target -PackageRoot $package -ApproveHooks).exit_code | Should -Be 3
            Get-Content (Join-Path $target '.ai-team/README.md') -Raw | Should -Be 'concurrent owner edit'
        }
        finally {
            if ($package) { Remove-Item $package -Recurse -Force -ErrorAction SilentlyContinue }
            Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'recovers a crashed first install containing a new verified managed path' {
        $target = New-SecurityTestProject
        try {
            $package = New-ModifiedTestPackage {
                param($root)
                Set-Content -LiteralPath (Join-Path $root '.ai-team/new-managed.txt') -Value 'new verified file' -NoNewline
            }
            $global:AITeamSecurityPath = $target
            $global:AITeamSecurityPackage = $package
            $plan = InModuleScope AITeam { New-AITeamDeploymentPlan -Path $global:AITeamSecurityPath -PackageRoot $global:AITeamSecurityPackage -ApproveHooks }
            $newEntry = @($plan.entries | Where-Object relative_path -eq '.ai-team/new-managed.txt')[0]
            $newIndex = [Array]::IndexOf([object[]]$plan.entries, $newEntry)
            $newIndex | Should -BeGreaterOrEqual 0

            (Invoke-TrustedTestInstall -Path $target -PackageRoot $package -ApproveHooks -FailurePoint "after-rename:$newIndex").exit_code | Should -Not -Be 0
            Test-Path -LiteralPath (Join-Path $target '.ai-team/new-managed.txt') | Should -BeTrue
            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 0
            Test-Path -LiteralPath (Join-Path $target '.ai-team/new-managed.txt') | Should -BeFalse
        }
        finally {
            if ($package) { Remove-Item $package -Recurse -Force -ErrorAction SilentlyContinue }
            Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'cleans only a validated pre-journal transaction and bounds orphan proof retention' {
        $target = New-SecurityTestProject
        try {
            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 0
            $global:AITeamSecurityPath = $target
            $paths = InModuleScope AITeam { Get-AITeamDeploymentPaths -Path $global:AITeamSecurityPath }
            $locked = New-SecurityTransactionArtifacts -Paths $paths -TargetPath $target -TransactionId ('d' * 32) -TimestampUtc ([DateTime]::UtcNow.AddHours(-1))
            $orphans = for ($index = 1; $index -le 5; $index++) {
                $transactionId = ([string]$index) * 32
                New-SecurityTransactionArtifacts -Paths $paths -TargetPath $target -TransactionId $transactionId -TimestampUtc ([DateTime]::UtcNow.AddMinutes(-1 * (6 - $index)))
            }
            $newestOrphan = $orphans[-1]
            $global:AITeamSecurityPaths = $paths
            $global:AITeamSecurityLockedTransaction = $locked
            InModuleScope AITeam {
                Write-AITeamAtomicJson -Paths $global:AITeamSecurityPaths -Path $global:AITeamSecurityPaths.lock_path -Value ([ordered]@{
                    schema_version=3;process_id=2147483647;started_at_utc='2000-01-01T00:00:00Z'
                    transaction_id=$global:AITeamSecurityLockedTransaction.transaction_id
                    authorization_path=$global:AITeamSecurityLockedTransaction.authorization_path
                    authorization_hash=$global:AITeamSecurityLockedTransaction.authorization_hash
                    simulated_crash=$true
                })
            }
            Test-Path -LiteralPath $paths.journal_path | Should -BeFalse

            $result = Invoke-TrustedTestInstall -Path $target -ApproveHooks
            $result.exit_code | Should -Be 0 -Because ($result.errors -join '; ')
            foreach ($path in @($locked.authorization_path,$locked.proof_paths.artifact_path,$locked.proof_paths.bundle_path,$locked.proof_paths.manifest_path)) {
                Test-Path -LiteralPath $path | Should -BeFalse
            }
            foreach ($path in @($newestOrphan.authorization_path,$newestOrphan.proof_paths.artifact_path,$newestOrphan.proof_paths.bundle_path,$newestOrphan.proof_paths.manifest_path)) {
                Test-Path -LiteralPath $path | Should -BeTrue
            }
            $retainedTransactionIds = @(Get-ChildItem -LiteralPath $paths.metadata_root -File -Force | ForEach-Object {
                if ($_.Name -match '^transaction-([a-f0-9]{32})\.(?:authorization\.json|release\.zip|intoto\.jsonl|package-manifest\.json)$') { $Matches[1] }
            } | Sort-Object -Unique)
            $retainedTransactionIds.Count | Should -BeLessOrEqual 3
            $retainedTransactionIds | Should -Contain $newestOrphan.transaction_id
        }
        finally {
            Remove-Variable AITeamSecurityPaths,AITeamSecurityLockedTransaction -Scope Global -ErrorAction SilentlyContinue
            Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'rejects linked metadata roots and verifies owner-only metadata protection' {
        if (-not $IsWindows) { Set-ItResult -Skipped -Because 'Linked metadata-root protection validation is Windows-specific'; return }
        $target = New-SecurityTestProject
        $external = Join-Path ([IO.Path]::GetTempPath()) "ai-team-metadata-external-$(New-Guid)"
        New-Item -ItemType Directory $external | Out-Null
        try {
            $global:AITeamSecurityPath = $target
            $paths = InModuleScope AITeam { Get-AITeamDeploymentPaths -Path $global:AITeamSecurityPath }
            try { New-Item -ItemType Junction -Path $paths.metadata_root -Target $external -ErrorAction Stop | Out-Null }
            catch { Set-ItResult -Skipped -Because "Junction unavailable: $($_.Exception.Message)"; return }
            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 3
            @(Get-ChildItem $external -Force).Count | Should -Be 0
            Remove-Item $paths.metadata_root -Force

            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 0
            $global:AITeamSecurityMetadata = $paths.metadata_root
            InModuleScope AITeam { Test-AITeamMetadataSecurity -Path $global:AITeamSecurityMetadata | Should -BeTrue }
            if ($IsWindows) { (Get-Acl $paths.metadata_root).AreAccessRulesProtected | Should -BeTrue }
        }
        finally {
            Remove-Variable AITeamSecurityMetadata -Scope Global -ErrorAction SilentlyContinue
            Remove-Item $target,$external -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'never cleans through a metadata-root junction when lock acquisition fails' {
        if (-not $IsWindows) { Set-ItResult -Skipped -Because 'Metadata-root junction cleanup validation is Windows-specific'; return }
        $target = New-SecurityTestProject
        $external = Join-Path ([IO.Path]::GetTempPath()) "ai-team-cleanup-external-$(New-Guid)"
        New-Item -ItemType Directory -Path $external | Out-Null
        try {
            $global:AITeamSecurityPath = $target
            $global:AITeamSecurityPackage = $repoRoot
            $plan = InModuleScope AITeam { New-AITeamDeploymentPlan -Path $global:AITeamSecurityPath -PackageRoot $global:AITeamSecurityPackage -ApproveHooks }
            $paths = InModuleScope AITeam { Get-AITeamDeploymentPaths -Path $global:AITeamSecurityPath }
            Set-Content -LiteralPath (Join-Path $external 'deployment.lock.json') -Value 'external-lock' -NoNewline
            1..5 | ForEach-Object {
                $backup = Join-Path $external "backups/backup-$_"
                New-Item -ItemType Directory -Path $backup -Force | Out-Null
                Set-Content -LiteralPath (Join-Path $backup 'owner.txt') -Value "owner-$_" -NoNewline
            }
            try { New-Item -ItemType Junction -Path $paths.metadata_root -Target $external -ErrorAction Stop | Out-Null }
            catch { Set-ItResult -Skipped -Because "Junction unavailable: $($_.Exception.Message)"; return }
            $before = Get-TreeDigest -Path $external
            $global:AITeamSecurityPlan = $plan

            { InModuleScope AITeam { Invoke-AITeamDeploymentPlan -Plan $global:AITeamSecurityPlan -ApproveHooks } } | Should -Throw
            (Get-TreeDigest -Path $external) | Should -Be $before
            Get-Content -LiteralPath (Join-Path $external 'deployment.lock.json') -Raw | Should -Be 'external-lock'
        }
        finally {
            Remove-Variable AITeamSecurityPlan -Scope Global -ErrorAction SilentlyContinue
            Remove-Item $target,$external -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'fails closed when a destination is substituted with a hard link after planning' {
        $target = New-SecurityTestProject
        $external = Join-Path ([IO.Path]::GetTempPath()) "ai-team-race-external-$(New-Guid).txt"
        try {
            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 0
            $package = New-ModifiedTestPackage { param($root) Add-Content (Join-Path $root '.ai-team/README.md') "`nrace release" }
            Set-Content -LiteralPath $external -Value 'external owner bytes' -NoNewline
            $global:AITeamSecurityRaceExternal = $external
            $race = {
                param($entry)
                if ($entry.relative_path -eq '.ai-team/README.md') {
                    Remove-Item -LiteralPath $entry.target_path -Force
                    New-Item -ItemType HardLink -Path $entry.target_path -Target $global:AITeamSecurityRaceExternal | Out-Null
                }
            }

            $result = Invoke-TrustedTestInstall -Path $target -PackageRoot $package -ApproveHooks -BeforeCommit $race
            $result.exit_code | Should -Be 3
            Get-Content -LiteralPath $external -Raw | Should -Be 'external owner bytes'
        }
        finally {
            Remove-Variable AITeamSecurityRaceExternal -Scope Global -ErrorAction SilentlyContinue
            if ($package) { Remove-Item $package -Recurse -Force -ErrorAction SilentlyContinue }
            Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item $external -Force -ErrorAction SilentlyContinue
        }
    }

    It 'rejects inverted nested and non-standalone marker structures before staging' {
        $cases = @(
            '<!-- END AI-TEAM MANAGED BLOCK -->`ntext`n<!-- BEGIN AI-TEAM MANAGED BLOCK -->',
            '<!-- BEGIN AI-TEAM MANAGED BLOCK -->`n<!-- BEGIN AI-TEAM MANAGED BLOCK -->`n<!-- END AI-TEAM MANAGED BLOCK -->`n<!-- END AI-TEAM MANAGED BLOCK -->',
            'prefix <!-- BEGIN AI-TEAM MANAGED BLOCK -->`ntext`n<!-- END AI-TEAM MANAGED BLOCK --> suffix'
        )
        foreach ($content in $cases) {
            $target = New-SecurityTestProject
            try {
                Set-Content (Join-Path $target 'AGENTS.md') $content -NoNewline
                $before = Get-TreeDigest $target
                (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 3
                (Get-TreeDigest $target) | Should -Be $before
            }
            finally { Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'preserves BOM CRLF and every byte outside the exact managed block' {
        $target = New-SecurityTestProject
        try {
            $path = Join-Path $target 'AGENTS.md'
            $prefix = "# owner`r`n  trailing spaces   `r`n"
            $oldBlock = "<!-- BEGIN AI-TEAM MANAGED BLOCK -->`r`nold`r`n<!-- END AI-TEAM MANAGED BLOCK -->"
            $suffix = "`r`n`r`nowner suffix  `r`n"
            $bom = [byte[]](0xEF,0xBB,0xBF)
            [IO.File]::WriteAllBytes($path, $bom + [Text.Encoding]::UTF8.GetBytes($prefix + $oldBlock + $suffix))

            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 0
            $after = [IO.File]::ReadAllBytes($path)
            $after[0..2] | Should -Be $bom
            [Text.Encoding]::UTF8.GetString($after) | Should -Match ([regex]::Escape($prefix))
            [Text.Encoding]::UTF8.GetString($after) | Should -Match ([regex]::Escape($suffix) + '$')
            [Text.Encoding]::UTF8.GetString($after) | Should -Not -Match '(?<!\r)\n'
        }
        finally { Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'uses one pure planner for preview and apply including seeds blocks and hook consent' {
        $target = New-SecurityTestProject
        try {
            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 0
            Set-Content (Join-Path $target '.ai-team/runtime/plan-gate-state.json') '{"owner":"preserve"}' -NoNewline
            $package = New-ModifiedTestPackage { param($root) Set-Content (Join-Path $root '.github/hooks/plan-gate.json') '{"changed":true}' -NoNewline }
            $global:AITeamSecurityPath = $target; $global:AITeamSecurityPackage = $package
            $withoutConsent = InModuleScope AITeam { New-AITeamDeploymentPlan -Path $global:AITeamSecurityPath -PackageRoot $global:AITeamSecurityPackage }
            $withoutConsent.conflicts -join ' ' | Should -Match 'hook'
            $plan = InModuleScope AITeam { New-AITeamDeploymentPlan -Path $global:AITeamSecurityPath -PackageRoot $global:AITeamSecurityPackage -ApproveHooks }
            @($plan.changed_files) | Should -Contain '.github/hooks/plan-gate.json'
            @($plan.changed_files) | Should -Not -Contain '.ai-team/runtime/plan-gate-state.json'
            (Invoke-TrustedTestInstall -Path $target -PackageRoot $package -ApproveHooks).changed_files | Should -Be $plan.changed_files
            Get-Content (Join-Path $target '.ai-team/runtime/plan-gate-state.json') -Raw | Should -Be '{"owner":"preserve"}'
        }
        finally {
            if ($package) { Remove-Item $package -Recurse -Force -ErrorAction SilentlyContinue }
            Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'rejects requested release identity mismatch and semantic downgrade' {
        $target = New-SecurityTestProject
        try {
            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 0
            $global:AITeamSecurityTarget = $target
            $global:AITeamSecurityRepo = $repoRoot
            Mock -ModuleName AITeam Test-AITeamRemoteToolFloor { [PSCustomObject]@{ healthy=$true; errors=@() } }
            Mock -ModuleName AITeam Resolve-AITeamStableRelease { [PSCustomObject]@{ version='5.1.0'; package_root=$global:AITeamSecurityRepo; artifact_path='artifact.zip'; bundle_path='bundle.jsonl' } }
            Mock -ModuleName AITeam Test-AITeamReleaseAttestation { [PSCustomObject]@{ verified=$true; command=[PSCustomObject]@{ SourceRef='refs/tags/v5.1.0' } } }
            (Update-AITeamProject -Path $target -Version '5.1.0' -ApproveHooks).errors -join ' ' | Should -Match 'downgrade'

            Mock -ModuleName AITeam Resolve-AITeamStableRelease { [PSCustomObject]@{ version='5.2.0'; package_root=$global:AITeamSecurityRepo; artifact_path='artifact.zip'; bundle_path='bundle.jsonl' } }
            Mock -ModuleName AITeam Test-AITeamReleaseAttestation { [PSCustomObject]@{ verified=$true; command=[PSCustomObject]@{ SourceRef='refs/tags/v9.9.9' } } }
            (Update-AITeamProject -Path $target -Version '5.3.0' -ApproveHooks).errors -join ' ' | Should -Match 'identity|requested|source ref'
        }
        finally {
            Remove-Variable AITeamSecurityTarget,AITeamSecurityRepo -Scope Global -ErrorAction SilentlyContinue
            Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'requires the module manifest version to equal the attested release identity' {
        $package = New-ModifiedTestPackage {
            param($root)
            $moduleManifest = Join-Path $root '.ai-team/powershell/AITeam/AITeam.psd1'
            (Get-Content -LiteralPath $moduleManifest -Raw) -replace "ModuleVersion\s*=\s*'5\.2\.0'", "ModuleVersion     = '5.1.0'" |
                Set-Content -LiteralPath $moduleManifest -Encoding utf8 -NoNewline
        }
        try {
            $global:AITeamSecurityPackage = $package
            {
                InModuleScope AITeam {
                    Assert-AITeamReleaseIdentity -PackageRoot $global:AITeamSecurityPackage -RequestedVersion '5.2.0' -ResolvedVersion '5.2.0' -Attestation ([PSCustomObject]@{ verified=$true; command=[PSCustomObject]@{ SourceRef='refs/tags/v5.2.0' } })
                }
            } | Should -Throw -ExpectedMessage '*module version*'
        }
        finally { Remove-Item $package -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'bounds retained backups even across repeated failed deployments' {
        $target = New-SecurityTestProject
        try {
            (Invoke-TrustedTestInstall -Path $target -ApproveHooks).exit_code | Should -Be 0
            $package = New-ModifiedTestPackage { param($root) Add-Content (Join-Path $root '.ai-team/README.md') "`nfailed release" }
            1..5 | ForEach-Object { (Invoke-TrustedTestInstall -Path $target -PackageRoot $package -ApproveHooks -FailurePoint 'after-rename:0').exit_code | Should -Not -Be 0 }
            $global:AITeamSecurityPath = $target
            $paths = InModuleScope AITeam { Get-AITeamDeploymentPaths -Path $global:AITeamSecurityPath }
            @(Get-ChildItem $paths.backup_root -Directory -ErrorAction SilentlyContinue).Count | Should -BeLessOrEqual 3
        }
        finally {
            if ($package) { Remove-Item $package -Recurse -Force -ErrorAction SilentlyContinue }
            Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
