$ErrorActionPreference = 'Stop'
$appRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$dataRoot = (Resolve-Path (Join-Path $appRoot '../Data')).Path
$checks = [ordered]@{}
Push-Location -LiteralPath $appRoot
try {
    foreach ($relative in @('pubspec.lock', 'android/key.properties', 'android/gradle.properties', 'android/app/build.gradle.kts', 'ios/Podfile', 'assets/geometry.json', 'assets/icon.png', 'assets/en.json')) {
        $checks[$relative] = Test-Path -LiteralPath (Join-Path $appRoot $relative) -PathType Leaf
    }
    $checks['exactTable'] = (Get-FileHash -LiteralPath 'assets/distances.bin' -Algorithm SHA256).Hash.ToLowerInvariant() -eq 'c88f6d79e203d24b0234b04f1b5e1852473ec504f3013d7904e89153518525ab'
    $checks['beginnerTable'] = (Get-FileHash -LiteralPath 'assets/beginner.bin' -Algorithm SHA256).Hash.ToLowerInvariant() -eq 'c72c46d1d8149a34b1c2c675df8ec2d7dcd8a306feaf8cc5a04347645976c18f'
    & java 'tool/VerifySigning.java'
    $checks['signingKey'] = $LASTEXITCODE -eq 0
    $doctorLines = & flutter doctor -v 2>&1
    $doctorText = $doctorLines -join "`n"
    $checks['androidToolchain'] = $doctorText.Contains('Android toolchain') -and $doctorText.Contains('Java version')
    $checks['androidLicenses'] = $doctorText.Contains('All Android licenses accepted') -or ($doctorText.Contains('[√] Android toolchain') -and -not $doctorText.Contains('licenses not accepted'))
    $failed = @($checks.Keys | Where-Object { -not $checks[$_] })
    $report = [ordered]@{
        checkedAt = (Get-Date).ToUniversalTime().ToString('o')
        version = ((Get-Content -LiteralPath 'pubspec.yaml' | Select-String '^version:').Line -replace '^version:\s*', '')
        checks = $checks
        readyForUserAndroidBuild = $failed.Count -eq 0
        remaining = $failed
        packagesGenerated = $false
        nativeRuntimeVerified = $false
    }
    $report | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $dataRoot 'BUILD_PREFLIGHT.json') -Encoding UTF8
    foreach ($name in $checks.Keys) {
        $label = if ($checks[$name]) { 'OK' } else { 'ACTION REQUIRED' }
        Write-Output "$label - $name"
    }
    if (-not $checks['androidLicenses']) {
        Write-Output 'Before the final build, review and accept the Android SDK licenses yourself: flutter doctor --android-licenses'
    }
    if ($failed.Count -gt 0) { exit 2 }
} finally {
    Pop-Location
}
