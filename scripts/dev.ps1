# Windows entry: Flutter spawns the Bun sidecar itself.
# Optional: `$env:ZORA_BIND_LAN=1` to expose the agent on the LAN.
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")

if (-not (Get-Command bun -ErrorAction SilentlyContinue)) {
    throw "bun not found. Install from https://bun.sh"
}
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw "flutter not found. Install the Flutter SDK and add it to PATH."
}

bun scripts/link_zora_core.ts
Set-Location apps/zora_flutter
flutter pub get
flutter run -d windows
