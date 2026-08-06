# CI Script Layout

This folder contains deterministic CI checks for ai-team governance.

## Execution Order

1. Assert-WorkflowContracts.ps1
2. Assert-MockedTranscripts.ps1
3. Assert-PolicySecurity.ps1
4. Assert-HallucinationAndCost.ps1
5. Assert-HarnessIntegrity.ps1
6. Assert-ScenarioMatrix.ps1
7. Assert-RepositoryStructure.ps1
8. Merge-CiReports.ps1

Use Invoke-CiVerification.ps1 to run all suites.

## Why This Structure Scales

- Single-responsibility scripts keep checks readable and maintainable.
- Report-per-suite JSON outputs simplify debugging and trend tracking.
- A central merge step enforces aggregate policy thresholds.
