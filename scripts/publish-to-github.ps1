param(
  [Parameter(Mandatory = $true)]
  [string]$RepositoryUrl,
  [string]$ProjectPath = 'E:\work\working\web'
)

$ErrorActionPreference = 'Stop'
Set-Location $ProjectPath

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
  throw 'Git is not installed or not available in PATH.'
}

if (-not (Test-Path '.git')) {
  git init
}

git branch -M main
git add -A

$HasChanges = $false
git diff --cached --quiet
if ($LASTEXITCODE -ne 0) { $HasChanges = $true }
if ($HasChanges) {
  git commit -m "Initial test fixture website project scaffold"
} else {
  Write-Host 'No staged changes to commit.' -ForegroundColor Yellow
}

$Remote = git remote get-url origin 2>$null
if ($LASTEXITCODE -eq 0 -and $Remote) {
  if ($Remote -ne $RepositoryUrl) {
    git remote set-url origin $RepositoryUrl
  }
} else {
  git remote add origin $RepositoryUrl
}

git push -u origin main
Write-Host "Pushed main to $RepositoryUrl" -ForegroundColor Green
