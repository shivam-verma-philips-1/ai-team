[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Arguments
)

$ErrorActionPreference = 'Stop'
Import-Module -Name (Join-Path $PSScriptRoot 'powershell/AITeam/AITeam.psd1') -Force
$result = Invoke-AITeamCli -Arguments $Arguments
if ($result -is [string]) {
    $jsonResult = $result | ConvertFrom-Json -ErrorAction Stop
    Write-Output $result
    exit $jsonResult.exit_code
}
$result | ConvertTo-Json -Depth 16 -Compress | Write-Output
exit $result.exit_code
