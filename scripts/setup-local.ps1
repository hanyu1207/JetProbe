param(
  [switch]$WithLocalDatabase,
  [string]$ProjectPath = 'E:\work\working\web'
)

$ErrorActionPreference = 'Stop'
Set-Location $ProjectPath

if (-not (Get-Command node -ErrorAction SilentlyContinue)) { throw 'Node.js is not installed.' }
$NodeVersion = node -p "process.versions.node"
$Parts = $NodeVersion.Split('.') | ForEach-Object { [int]$_ }
if (($Parts[0] -lt 22) -or ($Parts[0] -eq 22 -and $Parts[1] -lt 12)) {
  throw "Node.js 22.12+ is required. Current version: $NodeVersion"
}

Write-Host 'Installing npm dependencies...' -ForegroundColor Cyan
npm install
if ($LASTEXITCODE -ne 0) { throw 'npm install failed.' }

Write-Host 'Generating Cloudflare Worker types...' -ForegroundColor Cyan
npx wrangler types
if ($LASTEXITCODE -ne 0) { throw 'wrangler types failed.' }

if ($WithLocalDatabase) {
  if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { throw 'Docker Desktop is required for local Supabase.' }
  Write-Host 'Starting local Supabase...' -ForegroundColor Cyan
  npx supabase start
  if ($LASTEXITCODE -ne 0) { throw 'Supabase start failed.' }
  npx supabase db reset
  if ($LASTEXITCODE -ne 0) { throw 'Supabase migration/seed failed.' }
  npx supabase test db
  if ($LASTEXITCODE -ne 0) { throw 'Supabase pgTAP tests failed.' }
}

Write-Host 'Local setup completed.' -ForegroundColor Green
Write-Host 'Run: npm run dev'
