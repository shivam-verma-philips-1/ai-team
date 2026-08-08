Describe "Session memory runtime" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." "..")).Path
        $writeScript = Join-Path $repoRoot ".ai-team" "runtime" "scripts" "Write-SessionMemory.ps1"
        $searchScript = Join-Path $repoRoot ".ai-team" "runtime" "scripts" "Search-SessionMemory.ps1"
    }

    It "Write-SessionMemory.ps1 parses cleanly" {
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($writeScript, [ref]$null, [ref]$errors)
        $errors.Count | Should -Be 0
    }

    It "Search-SessionMemory.ps1 parses cleanly" {
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($searchScript, [ref]$null, [ref]$errors)
        $errors.Count | Should -Be 0
    }

    Context "Write behavior" {
        BeforeAll {
            $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-memory-test-$(New-Guid)"
            New-Item -ItemType Directory -Path $tmpDir | Out-Null
            $lt = [char]60
            $gt = [char]62
            $secretFinding = "root cause is X and " + $lt + "private" + $gt + "secret-token-abc123" + $lt + "/private" + $gt + " should not leak"
            & $writeScript -SessionId "sess-1" -Project "demo" -Branch "main" -WorkType "bug" `
                -Outcome "completed" -KeyFindings @($secretFinding) -DecisionsMade @("approved fix Y") `
                -OpenQuestions @("what about Z") -Owner "repo_analyst" -Namespace "demo-ns" -RepoRoot $tmpDir
            $summaryPath = Join-Path $tmpDir "artifacts" "memory" "sessions" "sess-1" "summary.md"
            $indexPath = Join-Path $tmpDir "artifacts" "memory" "index.jsonl"
            $script:summaryText = Get-Content -LiteralPath $summaryPath -Raw
            $script:indexEntry = Get-Content -LiteralPath $indexPath | Select-Object -First 1 | ConvertFrom-Json
        }

        AfterAll {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It "writes a session summary with required fields" {
            $script:summaryText | Should -Match 'session_id:\s*"sess-1"'
            $script:summaryText | Should -Match 'namespace:\s*"demo-ns"'
            $script:summaryText | Should -Match 'owner:\s*"repo_analyst"'
        }

        It "redacts <private> blocks from the summary" {
            $script:summaryText | Should -Not -Match "secret-token-abc123"
            $script:summaryText | Should -Match "\[REDACTED\]"
        }

        It "appends an index entry with namespace and owner" {
            $script:indexEntry.session_id | Should -Be "sess-1"
            $script:indexEntry.namespace | Should -Be "demo-ns"
            $script:indexEntry.owner | Should -Be "repo_analyst"
        }

        It "redacts <private> blocks from the index keywords" {
            $script:indexEntry.keywords | Should -Not -Match "secret-token-abc123"
        }

        It "writes meta.yaml with a schema version" {
            $metaPath = Join-Path $tmpDir "artifacts" "memory" "meta.yaml"
            Test-Path -LiteralPath $metaPath | Should -BeTrue
            (Get-Content -LiteralPath $metaPath -Raw) | Should -Match "schema_version:"
        }
    }

    Context "Search behavior" {
        BeforeAll {
            $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-memory-search-$(New-Guid)"
            New-Item -ItemType Directory -Path $tmpDir | Out-Null
            & $writeScript -SessionId "sess-a" -Project "widget-service" -Branch "main" -WorkType "bug" `
                -Outcome "completed" -KeyFindings @("null pointer in widget loader") -Owner "repo_analyst" -RepoRoot $tmpDir
            & $writeScript -SessionId "sess-b" -Project "other-service" -Branch "main" -WorkType "story" `
                -Outcome "completed" -KeyFindings @("added pagination support") -Owner "repo_analyst" -RepoRoot $tmpDir
        }

        AfterAll {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It "returns relevance-scored matches for a keyword query" {
            $resultsJson = & $searchScript -Query "widget loader" -RepoRoot $tmpDir
            $results = $resultsJson | ConvertFrom-Json
            $results.Count | Should -Be 1
            $results[0].session_id | Should -Be "sess-a"
        }

        It "filters by work type" {
            $resultsJson = & $searchScript -Query "service" -WorkType "story" -RepoRoot $tmpDir
            $results = @($resultsJson | ConvertFrom-Json)
            $results.Count | Should -Be 1
            $results[0].session_id | Should -Be "sess-b"
        }

        It "returns an empty array when the memory index does not exist" {
            $emptyDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-memory-empty-$(New-Guid)"
            New-Item -ItemType Directory -Path $emptyDir | Out-Null
            try {
                $resultsJson = & $searchScript -Query "anything" -RepoRoot $emptyDir
                $resultsJson | Should -Be "[]"
            }
            finally {
                Remove-Item -LiteralPath $emptyDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
}
