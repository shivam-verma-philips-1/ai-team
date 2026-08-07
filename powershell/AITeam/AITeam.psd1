@{
    RootModule        = 'AITeam.psm1'
    ModuleVersion     = '5.2.0'
    GUID              = '1d933d27-e0c1-49d5-a9b4-9a1aeebd46e6'
    Author            = 'AI Team'
    CompanyName       = 'AI Team'
    Copyright         = '(c) AI Team'
    Description       = 'Trusted package metadata, integrity, and release attestation helpers for AI Team.'
    PowerShellVersion = '7.4'
    FunctionsToExport = @(
        'Get-AITeamCanonicalHash',
        'Get-AITeamManagedFileInventory',
        'Resolve-AITeamPackagePath',
        'Read-AITeamInstallState',
        'Test-AITeamPackageManifest',
        'New-AITeamPackageManifest',
        'New-AITeamAttestationVerificationCommand',
        'Test-AITeamReleaseAttestation',
        'New-AITeamProject',
        'Install-AITeamProject',
        'Get-AITeamStatus',
        'Update-AITeamProject',
        'Get-AITeamPreview',
        'Invoke-AITeamDoctor',
        'Update-AITeamModule',
        'Invoke-AITeamCli'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
    PrivateData       = @{
        PSData = @{
            Tags       = @('ai-team', 'integrity', 'attestation')
            ProjectUri = 'https://github.com/shivam-verma-philips-1/ai-team'
        }
    }
}
