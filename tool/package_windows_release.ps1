param(
    [switch]$SkipTests,
    [switch]$SkipBuild,
    [string]$OutputDir = "dist"
)

$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Set-Location $repoRoot

# 1. Read and validate version consistency across pubspec.yaml, update_checker.dart, and omnibili_setup.iss
$pubspecContent = Get-Content -Path (Join-Path $repoRoot "pubspec.yaml") -Raw
if ($pubspecContent -notmatch "(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)(?:\+[0-9]+)?") {
    throw "Could not parse semver version from pubspec.yaml"
}
$version = $Matches[1]

$updateCheckerContent = Get-Content -Path (Join-Path $repoRoot "lib\core\desktop\update_checker.dart") -Raw
if ($updateCheckerContent -notmatch "currentVersion\s*=\s*'([^']+)'") {
    throw "Could not parse currentVersion from lib\core\desktop\update_checker.dart"
}
$checkerVersion = $Matches[1]
if ($checkerVersion -ne $version) {
    throw "Version mismatch: pubspec.yaml ($version) != update_checker.dart ($checkerVersion)"
}

$issPath = Join-Path $repoRoot "windows\packaging\exe\omnibili_setup.iss"
$issContent = Get-Content -Path $issPath -Raw
if ($issContent -notmatch "(?m)^AppVersion=([^\r\n]+)") {
    throw "Could not parse AppVersion from windows\packaging\exe\omnibili_setup.iss"
}
$issVersion = $Matches[1].Trim()
if ($issVersion -ne $version) {
    throw "Version mismatch: pubspec.yaml ($version) != omnibili_setup.iss ($issVersion)"
}

Write-Host "Packaging Omnibili v$version (Windows x64)..."

# 2. Optional static analysis & full test suite
if (-not $SkipTests) {
    Write-Host "Running flutter analyze..."
    flutter analyze
    if ($LASTEXITCODE -ne 0) {
        throw "flutter analyze failed with exit code $LASTEXITCODE"
    }

    Write-Host "Running flutter test..."
    flutter test
    if ($LASTEXITCODE -ne 0) {
        throw "flutter test failed with exit code $LASTEXITCODE"
    }
}

# 3. Optional Windows Release build
if (-not $SkipBuild) {
    Write-Host "Running flutter build windows --release..."
    flutter build windows --release
    if ($LASTEXITCODE -ne 0) {
        throw "flutter build windows --release failed with exit code $LASTEXITCODE"
    }
}

$releaseDir = Join-Path $repoRoot "build\windows\x64\runner\Release"
$exePath = Join-Path $releaseDir "omnibili.exe"
if (-not (Test-Path $exePath)) {
    throw "Release executable not found: $exePath"
}

# 4. Prepare output directory
$outPath = if ([System.IO.Path]::IsPathRooted($OutputDir)) {
    $OutputDir
} else {
    Join-Path $repoRoot $OutputDir
}
if (-not (Test-Path $outPath)) {
    New-Item -ItemType Directory -Path $outPath -Force | Out-Null
}

# 5. Create portable ZIP archive
$zipName = "Omnibili-v$version-windows-x64-portable.zip"
$zipPath = Join-Path $outPath $zipName
if (Test-Path $zipPath) {
    Remove-Item -Path $zipPath -Force
}
Write-Host "Creating portable archive: $zipPath"
Compress-Archive -Path (Join-Path $releaseDir "*") -DestinationPath $zipPath -CompressionLevel Optimal -Force

# 6. Optional Inno Setup installer if ISCC.exe is available
$isccExe = $null
$isccCmd = Get-Command iscc -ErrorAction SilentlyContinue
if ($isccCmd) {
    $isccExe = $isccCmd.Source
} elseif (Test-Path "C:\Program Files (x86)\Inno Setup 6\ISCC.exe") {
    $isccExe = "C:\Program Files (x86)\Inno Setup 6\ISCC.exe"
} elseif (Test-Path "C:\Program Files\Inno Setup 6\ISCC.exe") {
    $isccExe = "C:\Program Files\Inno Setup 6\ISCC.exe"
}

if ($isccExe) {
    Write-Host "Found Inno Setup compiler: $isccExe. Building installer..."
    & $isccExe "/O$outPath" $issPath
    if ($LASTEXITCODE -ne 0) {
        throw "ISCC failed with exit code $LASTEXITCODE"
    }
} else {
    Write-Host "Note: Inno Setup (ISCC.exe) not installed; skipped .exe installer and produced portable ZIP."
}

# 7. Generate SHA256SUMS.txt
$artifacts = Get-ChildItem -Path $outPath -File | Where-Object { $_.Extension -in @(".zip", ".exe") } | Sort-Object Name
$sumLines = @()
foreach ($art in $artifacts) {
    $hash = (Get-FileHash -Path $art.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    $sizeMb = [math]::Round($art.Length / 1MB, 2)
    $sumLines += "$hash  $($art.Name)"
    Write-Host ("Artifact: {0} ({1} MB) SHA256={2}" -f $art.FullName, $sizeMb, $hash)
}
$sumsPath = Join-Path $outPath "SHA256SUMS.txt"
Set-Content -Path $sumsPath -Value ($sumLines -join "`r`n") -Encoding UTF8
Write-Host "Wrote checksums: $sumsPath"
