param(
  [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path -LiteralPath $ProjectRoot).Path
$webRoot = Join-Path $repoRoot 'web'
$lockPath = Join-Path $repoRoot 'pubspec.lock'

if (-not (Test-Path -LiteralPath $webRoot -PathType Container)) {
  throw "Flutter Web shell is missing: $webRoot"
}
if (-not (Test-Path -LiteralPath $lockPath -PathType Leaf)) {
  throw "pubspec.lock is missing: $lockPath"
}

$lockText = [IO.File]::ReadAllText($lockPath)
if ($lockText -match '(?m)^  (drift|sqlite3|sqlite3_flutter_libs|sqflite):') { throw 'Retired browser database dependency is present.' }
foreach ($retired in @('drift_worker.js', 'sqlite3.wasm')) {
  if (Test-Path (Join-Path $webRoot $retired)) { throw "Retired browser asset: $retired" }
}

$indexPath = Join-Path $webRoot 'index.html'
$manifestPath = Join-Path $webRoot 'manifest.json'
$serviceWorkerCleanupPath = Join-Path $webRoot 'disable_flutter_service_worker.js'
foreach ($requiredPath in @(
    $indexPath,
    $manifestPath,
    $serviceWorkerCleanupPath
  )) {
  if (-not (Test-Path -LiteralPath $requiredPath -PathType Leaf)) {
    throw "Required Flutter Web file is missing: $requiredPath"
  }
}

$indexText = [System.IO.File]::ReadAllText($indexPath)
if (-not $indexText.Contains('<base href="$FLUTTER_BASE_HREF">')) {
  throw 'web/index.html must use the Flutter base-href placeholder.'
}
if (-not $indexText.Contains('src="disable_flutter_service_worker.js"')) {
  throw 'web/index.html must load the legacy Flutter service-worker cleanup.'
}
if ($indexText.Contains('src="flutter_bootstrap.js"')) {
  throw 'web/index.html must load Flutter through the shared loading shell.'
}
if (-not $indexText.Contains('id="app-loading"') -or -not $indexText.Contains('Loading...')) {
  throw 'web/index.html must display Loading... before Flutter starts.'
}

$serviceWorkerCleanupText = [System.IO.File]::ReadAllText(
  $serviceWorkerCleanupPath
)
foreach ($requiredToken in @(
    'navigator.serviceWorker.getRegistrations()',
    'registration.unregister()',
    "'flutter-app-manifest'",
    "'flutter-temp-cache'",
    "'flutter-app-cache'",
    "const stableScopePath = appSegment ? ``/`${appSegment}/`` : '/'",
    'registration.scope.startsWith(appScope)',
    "script.src = 'flutter_bootstrap.js'"
  )) {
  if (-not $serviceWorkerCleanupText.Contains($requiredToken)) {
    throw "Service-worker cleanup is missing required token: $requiredToken"
  }
}

$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
if (
  $manifest.name -cne 'Agent Tutor' -or
  $manifest.id -cne '/agent/' -or
  $manifest.start_url -cne '/agent/' -or
  $manifest.scope -cne '/agent/'
) {
  throw 'web/manifest.json has invalid Tutor1on1 PWA metadata.'
}

& node --check $serviceWorkerCleanupPath
if ($LASTEXITCODE -ne 0) {
  throw "Service-worker cleanup validation failed with exit code $LASTEXITCODE."
}

Write-Host 'PASS Agent Tutor shell without a browser learning database'
