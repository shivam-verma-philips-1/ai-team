param()

$ErrorActionPreference = "Stop"

# Best-effort SessionStart hook: this event name is unverified across VS Code / Codex harnesses.
# The guaranteed activation path is the "Session Bootstrap" section in AGENTS.md / copilot-instructions.md
# (see ai-team/skills/using-ai-team/SKILL.md). This script only adds a reminder when the harness
# does invoke it; its absence does not weaken the bootstrap contract.

function New-HookResponse {
    param(
        [string]$Reason
    )

    @{
        hookSpecificOutput = @{
            hookEventName = "SessionStart"
            additionalContext = $Reason
        }
    } | ConvertTo-Json -Depth 4 -Compress
}

# Consume stdin (some harnesses pass session payload here); content is not required for this hook.
$null = [Console]::In.ReadToEnd()

$bootstrapPath = "ai-team/skills/using-ai-team/SKILL.md"
$reason = "AI Team session bootstrap: read $bootstrapPath before responding. Check ai-team/skills/ for a relevant skill before any response, including clarifying questions. Process skills (brainstorming, systematic-debugging, writing-plans) take priority over implementation-detail skills."

Write-Output (New-HookResponse -Reason $reason)
