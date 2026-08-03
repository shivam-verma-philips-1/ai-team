Describe "Setup scripts contracts" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." ".." )).Path
        $setupScript = Join-Path $repoRoot "setup-ai-team.ps1"
        $installScript = Join-Path $repoRoot "install-ai-team-command.ps1"
    }

    It "setup-ai-team.ps1 parses cleanly" {
        $tokens = $null
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($setupScript, [ref]$tokens, [ref]$errors)
        ($errors | Measure-Object).Count | Should -Be 0
    }

    It "install-ai-team-command.ps1 parses cleanly" {
        $tokens = $null
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($installScript, [ref]$tokens, [ref]$errors)
        ($errors | Measure-Object).Count | Should -Be 0
    }

    It "setup-ai-team.ps1 includes workflow self-test verification instruction" {
        $content = Get-Content -LiteralPath $setupScript -Raw
        $content | Should -Match "test ai-team workflow"
    }

    It "setup-ai-team.ps1 warns when bootstrapping a child repo inside a multi-repo workspace" {
        $tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString())
        $workspaceRoot = Join-Path $tempRoot "workspace"
        $repoA = Join-Path $workspaceRoot "repo-a"
        $repoB = Join-Path $workspaceRoot "repo-b"

        try {
            New-Item -ItemType Directory -Path (Join-Path $repoA ".git") -Force | Out-Null
            New-Item -ItemType Directory -Path (Join-Path $repoB ".git") -Force | Out-Null

            & pwsh -ExecutionPolicy Bypass -File $setupScript -TargetProjectPath $repoA -Force | Out-Null

            $prepPath = Join-Path $repoA "ai-team-bootstrap-next-steps.md"
            $prepContent = Get-Content -LiteralPath $prepPath -Raw
            $escapedWorkspaceRoot = [regex]::Escape($workspaceRoot)

            $prepContent | Should -Match "Multi-Repo Workspace Note"
            $prepContent | Should -Match $escapedWorkspaceRoot
            $prepContent | Should -Match "Copilot only auto-loads ai-team from the folder you open in VS Code"
        }
        finally {
            if (Test-Path -LiteralPath $tempRoot) {
                Remove-Item -LiteralPath $tempRoot -Recurse -Force
            }
        }
    }
}
