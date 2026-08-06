param()

$ErrorActionPreference = "Stop"

function New-HookResponse {
    param(
        [ValidateSet("allow", "ask", "deny")]
        [string]$Decision,
        [string]$Reason
    )

    @{
        hookSpecificOutput = @{
            hookEventName = "PreToolUse"
            permissionDecision = $Decision
            permissionDecisionReason = $Reason
        }
    } | ConvertTo-Json -Depth 4 -Compress
}

function Get-ToolName {
    param(
        [object]$Payload,
        [string]$Raw
    )

    $candidates = @(
        $Payload.toolName,
        $Payload.tool,
        $Payload.name,
        $Payload.request.toolName,
        $Payload.request.tool,
        $Payload.hookEventInput.toolName,
        $Payload.hookEventInput.tool,
        $Payload.hookSpecificInput.toolName,
        $Payload.hookSpecificInput.tool
    ) | Where-Object { $_ }

    if ($candidates.Count -gt 0) {
        return [string]$candidates[0]
    }

    if ($Raw -match 'apply_patch|create_file|run_in_terminal|vscode_renameSymbol|edit') {
        return $Matches[0]
    }

    return ""
}

$rawInput = [Console]::In.ReadToEnd()
$payload = $null
if (-not [string]::IsNullOrWhiteSpace($rawInput)) {
    try {
        $payload = $rawInput | ConvertFrom-Json -Depth 20
    }
    catch {
        $payload = $null
    }
}

$toolName = Get-ToolName -Payload $payload -Raw $rawInput
$guardedTools = @("apply_patch", "create_file", "run_in_terminal", "vscode_renameSymbol", "edit")

if ($toolName -and ($guardedTools -notcontains $toolName)) {
    Write-Output (New-HookResponse -Decision "allow" -Reason "Non-mutating tool")
    exit 0
}

if ($rawInput -match 'Set-PlanGateState\.ps1|plan-gate-state\.json') {
    Write-Output (New-HookResponse -Decision "allow" -Reason "Plan-gate state management")
    exit 0
}

$statePath = Join-Path (Get-Location) "ai-team/runtime/plan-gate-state.json"
if (-not (Test-Path -LiteralPath $statePath)) {
    Write-Output (New-HookResponse -Decision "ask" -Reason "PLAN GATE state file missing; confirm approval before mutating the workspace")
    exit 0
}

try {
    $state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json -Depth 10
}
catch {
    Write-Output (New-HookResponse -Decision "ask" -Reason "PLAN GATE state file is unreadable; confirm approval before mutating the workspace")
    exit 0
}

if ($state.security_sign_off -eq "BLOCKED") {
    Write-Output (New-HookResponse -Decision "deny" -Reason "Security sign-off is BLOCKED")
    exit 0
}

if ($state.approved -eq $true) {
    Write-Output (New-HookResponse -Decision "allow" -Reason "PLAN GATE approved")
    exit 0
}

Write-Output (New-HookResponse -Decision "ask" -Reason "PLAN GATE not approved yet; request confirmation before mutating the workspace")
exit 0