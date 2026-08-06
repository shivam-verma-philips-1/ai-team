[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Query,
    [string]$WorkType = "",
    [int]$Limit = 10,
    [string]$RepoRoot = "."
)

$ErrorActionPreference = "Stop"

$indexPath = Join-Path $RepoRoot "artifacts/memory/index.jsonl"
if (-not (Test-Path -LiteralPath $indexPath)) {
    Write-Output "[]"
    exit 0
}

$queryTerms = @($Query -split '\s+' | Where-Object { $_ } | ForEach-Object { $_.ToLowerInvariant() })

$entries = @(Get-Content -LiteralPath $indexPath | Where-Object { $_ } | ForEach-Object { $_ | ConvertFrom-Json })

if ($WorkType) {
    $entries = @($entries | Where-Object { $_.work_type -eq $WorkType })
}

# Layer 1 index search: cheap keyword scoring only, never the full summary text.
$scored = foreach ($entry in $entries) {
    $haystack = "$($entry.keywords) $($entry.project) $($entry.work_type)".ToLowerInvariant()
    $score = 0
    foreach ($term in $queryTerms) {
        if ($haystack -like "*$term*") { $score++ }
    }
    if ($score -gt 0) {
        [PSCustomObject]@{
            id           = $entry.id
            session_id   = $entry.session_id
            date         = $entry.date
            project      = $entry.project
            work_type    = $entry.work_type
            relevance    = [math]::Round($score / [math]::Max($queryTerms.Count, 1), 2)
            summary_path = $entry.summary_path
        }
    }
}

$top = @($scored | Sort-Object -Property relevance -Descending | Select-Object -First $Limit)
$top | ConvertTo-Json -Depth 6 -AsArray
