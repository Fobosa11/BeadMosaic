param(
	[string]$Godot = $env:GODOT_BIN
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if (-not $Godot) {
	$command = Get-Command godot -ErrorAction SilentlyContinue
	if ($command) { $Godot = $command.Source }
}
if (-not $Godot) {
	throw "Set GODOT_BIN or pass -Godot C:\path\to\godot_console.exe"
}

Write-Host "== Core rules =="
& $Godot --headless --path $root --script res://tests/test_core.gd
if ($LASTEXITCODE -ne 0) { throw "Core tests failed" }

Write-Host "== UI smoke =="
& $Godot --headless --path $root res://tests/test_ui.tscn
if ($LASTEXITCODE -ne 0) { throw "UI tests failed" }

Write-Host "All checks passed."
