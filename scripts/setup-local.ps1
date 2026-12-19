param(
  [switch]$WithLocalDatabase,
  [string]$ProjectPath = (Split-Path -Parent $PSScriptRoot)
)
$ErrorActionPreference = 'Stop'
$ProjectPath = (Resolve-Path -LiteralPath $ProjectPath).Path
Push-Location -LiteralPath $ProjectPath
try {
  if (-not (Test-Path -LiteralPath 'package.json')) { throw 'Project root must contain package.json.' }
  if (-not (Get-Command node -ErrorAction SilentlyContinue)) { throw 'Node.js is not installed.' }
  $NodeVersion = node -p "process.versions.node"
  if ($LASTEXITCODE -ne 0) { throw 'Unable to check Node.js version.' }
  $Parts = $NodeVersion.Split('.') | ForEach-Object { [int]$_ }
  if (($Parts[0] -lt 22) -or ($Parts[0] -eq 22 -and (($Parts[1] -lt 23) -or ($Parts[1] -eq 23 -and $Parts[2] -lt 4)))) {
    throw "Node.js 22.23.4+ is required. Current version: $NodeVersion"
  }
  if (-not (Test-Path -LiteralPath 'package-lock.json')) { throw 'Missing package-lock.json; restore the tracked lockfile first.' }
  Write-Host 'Installing locked npm dependencies...' -ForegroundColor Cyan
  npm.cmd ci
  if ($LASTEXITCODE -ne 0) { throw 'npm ci failed.' }
  if ($WithLocalDatabase) {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { throw 'Docker Desktop is required for local Supabase.' }
    docker info --format '{{.ServerVersion}}'
    if ($LASTEXITCODE -ne 0) { throw 'Docker daemon is not available. Start Docker Desktop.' }
    npx.cmd supabase start
    if ($LASTEXITCODE -ne 0) { throw 'Supabase start failed.' }
    Write-Host 'Local database started. No database reset performed. Review migration/test instructions in the manual.' -ForegroundColor Yellow
  }
  Write-Host 'Local setup completed.' -ForegroundColor Green
  Write-Host 'Run: npm.cmd run dev'
} finally {
  Pop-Location
}
