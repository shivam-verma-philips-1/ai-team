[CmdletBinding()]
param(
    [string]$RepoRoot = "."
)

$ErrorActionPreference = "Stop"

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path

& (Join-Path $scriptRoot "Assert-WorkflowContracts.ps1") -RepoRoot $RepoRoot
& (Join-Path $scriptRoot "Assert-MockedTranscripts.ps1") -RepoRoot $RepoRoot
& (Join-Path $scriptRoot "Assert-PolicySecurity.ps1") -RepoRoot $RepoRoot
& (Join-Path $scriptRoot "Assert-HallucinationAndCost.ps1") -RepoRoot $RepoRoot
& (Join-Path $scriptRoot "Assert-HarnessIntegrity.ps1") -RepoRoot $RepoRoot
& (Join-Path $scriptRoot "Assert-ScenarioMatrix.ps1") -RepoRoot $RepoRoot
& (Join-Path $scriptRoot "Assert-SkillLibrary.ps1") -RepoRoot $RepoRoot
& (Join-Path $scriptRoot "Assert-RepositoryStructure.ps1") -RepoRoot $RepoRoot
& (Join-Path $scriptRoot "Merge-CiReports.ps1") -RepoRoot $RepoRoot

Write-Host "All CI verification suites passed."
