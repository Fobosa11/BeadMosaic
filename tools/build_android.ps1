param(
	[string]$Godot = $env:GODOT_BIN,
	[string]$Jdk = $env:JAVA_HOME,
	[string]$AndroidSdk = $(if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { "" }),
	[string]$Output = "build/BeadMosaic-debug.apk"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if (-not $Godot) {
	$command = Get-Command godot -ErrorAction SilentlyContinue
	if ($command) {
		$Godot = $command.Source
	}
}
if (-not $Godot) {
	throw "Set GODOT_BIN or pass -Godot C:\path\to\godot_console.exe"
}
if (-not $Jdk) {
	throw "Set JAVA_HOME or pass -Jdk C:\path\to\jdk-17"
}
if (-not (Test-Path (Join-Path $Jdk "bin\java.exe"))) {
	throw "JDK 17 not found at: $Jdk"
}

# apksigner is finicky when Java's temp directory is locked down or read-only on
# Windows. Keep it inside the repository's ignored build folder.
$javaTemp = Join-Path $root "build\javatmp"
New-Item -ItemType Directory -Force -Path $javaTemp | Out-Null
$env:JAVA_HOME = $Jdk
$env:Path = "$(Join-Path $Jdk 'bin');$env:Path"
$env:TEMP = $javaTemp
$env:TMP = $javaTemp

$outputPath = if ([System.IO.Path]::IsPathRooted($Output)) { $Output } else { Join-Path $root $Output }
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $outputPath) | Out-Null

Write-Host "== Godot import =="
& $Godot --headless --path $root --import
if ($LASTEXITCODE -ne 0) { throw "Godot import failed ($LASTEXITCODE)" }

Write-Host "== Android debug export =="
& $Godot --headless --path $root --export-debug "Android" $outputPath
if ($LASTEXITCODE -ne 0) { throw "Android export failed ($LASTEXITCODE)" }
if (-not (Test-Path $outputPath)) { throw "APK was not produced: $outputPath" }

if ($AndroidSdk) {
	$apksigner = Join-Path $AndroidSdk "build-tools\34.0.0\apksigner.bat"
	if (Test-Path $apksigner) {
		Write-Host "== Verify signature =="
		& $apksigner verify --verbose $outputPath
		if ($LASTEXITCODE -ne 0) { throw "APK signature verification failed" }
	}
}

$apk = Get-Item $outputPath
Write-Host ("APK ready: {0} ({1:N1} MB)" -f $apk.FullName, ($apk.Length / 1MB))
Write-Host "Install with: adb install -r `"$($apk.FullName)`""
