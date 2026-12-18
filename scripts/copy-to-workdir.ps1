$ErrorActionPreference = 'Stop'
$Source = Split-Path -Parent $MyInvocation.MyCommand.Path
$Source = Split-Path -Parent $Source
$Target = 'E:\work\working\web'

if ($Source.TrimEnd('\') -ieq $Target.TrimEnd('\')) {
  Write-Host "Project is already in $Target" -ForegroundColor Green
  exit 0
}

New-Item -ItemType Directory -Force -Path $Target | Out-Null
robocopy $Source $Target /E /R:2 /W:1 /XD node_modules .git .astro dist .wrangler /XF .dev.vars .env .env.local .env.production
$Code = $LASTEXITCODE
if ($Code -ge 8) {
  throw "Robocopy failed with exit code $Code"
}
Write-Host "Project files copied to $Target" -ForegroundColor Green
Write-Host "Next: cd $Target; npm install; npm run dev"
