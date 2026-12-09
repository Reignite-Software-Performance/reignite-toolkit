<#
.SYNOPSIS
  Writes reignite-build.json for a build or deployment that cannot add the Reignite.BuildStamp package.

.DESCRIPTION
  Same file, same rules as the package: the CI system's variables first (GitHub Actions, Azure DevOps, GitLab, Bitbucket,
  Jenkins, TeamCity), then git, then the explicit parameters. Credentials in a remote URL are removed. Run it as a pipeline
  step after publish, pointing -Output at the folder that holds the app's assemblies:
    .NET Framework web app:  <publish folder>\bin
    .NET (ASP.NET Core):     <publish folder>

.EXAMPLE
  ./reignite-stamp.ps1 -Output ./publish/bin
.EXAMPLE
  ./reignite-stamp.ps1 -Output ./publish -Commit $env:MY_SHA -Repository https://github.com/acme/shop -Branch main -Required
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)] [string] $Output,
  [string] $Repository,
  [string] $Branch,
  [string] $Commit,
  [string] $BuildId,
  [string] $BuildUrl,
  [string] $RepoPath = (Get-Location).Path,
  # Fail (exit 1) when no commit can be found, instead of warning.
  [switch] $Required
)
$ErrorActionPreference = 'Stop'
$by = if ($Commit) { 'parameter' } else { '' }
function Use([string] $current, [string] $value) { if ($current) { $current } else { $value } }

if (-not $by -and $env:GITHUB_ACTIONS -eq 'true') {
  $by = 'github-actions'
  $Commit = Use $Commit $env:GITHUB_SHA
  $Repository = Use $Repository "$($env:GITHUB_SERVER_URL)/$($env:GITHUB_REPOSITORY)"
  $Branch = Use $Branch (Use $env:GITHUB_HEAD_REF $env:GITHUB_REF_NAME)
  $BuildId = Use $BuildId $env:GITHUB_RUN_ID
  $BuildUrl = Use $BuildUrl "$($env:GITHUB_SERVER_URL)/$($env:GITHUB_REPOSITORY)/actions/runs/$($env:GITHUB_RUN_ID)"
} elseif (-not $by -and $env:TF_BUILD -eq 'True') {
  $by = 'azure-devops'
  $Commit = Use $Commit $env:BUILD_SOURCEVERSION
  $Repository = Use $Repository $env:BUILD_REPOSITORY_URI
  $Branch = Use $Branch ($env:BUILD_SOURCEBRANCH -replace '^refs/heads/', '')
  $BuildId = Use $BuildId $env:BUILD_BUILDID
  if ($env:SYSTEM_COLLECTIONURI) { $BuildUrl = Use $BuildUrl "$($env:SYSTEM_COLLECTIONURI)$($env:SYSTEM_TEAMPROJECT)/_build/results?buildId=$($env:BUILD_BUILDID)" }
} elseif (-not $by -and $env:GITLAB_CI -eq 'true') {
  $by = 'gitlab'
  $Commit = Use $Commit $env:CI_COMMIT_SHA; $Repository = Use $Repository $env:CI_PROJECT_URL
  $Branch = Use $Branch $env:CI_COMMIT_REF_NAME; $BuildId = Use $BuildId $env:CI_PIPELINE_ID; $BuildUrl = Use $BuildUrl $env:CI_PIPELINE_URL
} elseif (-not $by -and $env:BITBUCKET_COMMIT) {
  $by = 'bitbucket'
  $Commit = Use $Commit $env:BITBUCKET_COMMIT; $Repository = Use $Repository $env:BITBUCKET_GIT_HTTP_ORIGIN
  $Branch = Use $Branch $env:BITBUCKET_BRANCH; $BuildId = Use $BuildId $env:BITBUCKET_BUILD_NUMBER
} elseif (-not $by -and $env:JENKINS_URL -and $env:GIT_COMMIT) {
  $by = 'jenkins'
  $Commit = Use $Commit $env:GIT_COMMIT; $Repository = Use $Repository $env:GIT_URL
  $Branch = Use $Branch ($env:GIT_BRANCH -replace '^origin/', ''); $BuildId = Use $BuildId $env:BUILD_NUMBER; $BuildUrl = Use $BuildUrl $env:BUILD_URL
} elseif (-not $by -and $env:TEAMCITY_VERSION -and $env:BUILD_VCS_NUMBER) {
  $by = 'teamcity'
  $Commit = Use $Commit $env:BUILD_VCS_NUMBER; $BuildId = Use $BuildId $env:BUILD_NUMBER
}

function Get-GitValue([string[]] $arguments) {
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) { return '' }
  $out = & git -C $RepoPath @arguments 2>$null
  if ($LASTEXITCODE -ne 0) { return '' }
  return "$out".Trim()
}
if (-not $Commit) { $Commit = Get-GitValue @('rev-parse', 'HEAD'); if ($Commit) { $by = 'git' } }
if (-not $Repository) { $Repository = Get-GitValue @('config', '--get', 'remote.origin.url') }
if (-not $Branch) { $b = Get-GitValue @('rev-parse', '--abbrev-ref', 'HEAD'); if ($b -and $b -ne 'HEAD') { $Branch = $b } }

# Never write credentials: https://user:token@host/... becomes https://host/...
$Repository = $Repository -replace '://[^/@]+@', '://'

if ($Commit -notmatch '^[0-9a-fA-F]{7,40}$') {
  $message = 'Reignite build stamp: no commit found, so production traces cannot be tied to this code. Pass -Commit or run from a git checkout.'
  if ($Required) { Write-Error $message; exit 1 }
  Write-Warning $message
  $Commit = ''
}

New-Item -ItemType Directory -Force -Path $Output | Out-Null
$stamp = [ordered]@{
  schemaVersion = 1
  repository    = $Repository
  branch        = $Branch
  commit        = $Commit
  buildId       = $BuildId
  buildUrl      = $BuildUrl
  builtUtc      = [DateTime]::UtcNow.ToString('o')
  stampedBy     = if ($by) { $by } else { 'none' }
  stampVersion  = '1.0.0'
}
$path = Join-Path $Output 'reignite-build.json'
# UTF-8 without a byte-order mark (Windows PowerShell 5 adds one with -Encoding utf8).
[System.IO.File]::WriteAllText($path, ($stamp | ConvertTo-Json), (New-Object System.Text.UTF8Encoding $false))
Write-Host "Reignite build stamp: $path (commit '$Commit', via $($stamp.stampedBy))"
