#!/usr/bin/env bash
# Скачивает закреплённую версию плагина GodotVR/godot_openxr_vendors в addons/.
# Версия и контрольная сумма закреплены, чтобы сборки были воспроизводимыми.
set -euo pipefail

VENDORS_VERSION="5.2.1-stable"
VENDORS_SHA256="feeac18cae3274b007607ddd032bdf4aaf3f1f60cba13619b7d7e02019dee2f8"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/addons/godotopenxrvendors"
CACHE="${ADDON_CACHE_DIR:-$ROOT/.addon_cache}"
ZIP="$CACHE/godotopenxrvendorsaddon-$VENDORS_VERSION.zip"

if [ -f "$DEST/plugin.gdextension" ] && [ -f "$DEST/.version" ] && [ "$(cat "$DEST/.version")" = "$VENDORS_VERSION" ]; then
  echo "godotopenxrvendors $VENDORS_VERSION уже установлен"
  exit 0
fi

mkdir -p "$CACHE"
if [ ! -f "$ZIP" ]; then
  curl -fsSL -o "$ZIP" "https://github.com/GodotVR/godot_openxr_vendors/releases/download/$VENDORS_VERSION/godotopenxrvendorsaddon.zip"
fi

ACTUAL="$( (command -v sha256sum >/dev/null && sha256sum "$ZIP" || shasum -a 256 "$ZIP") | cut -d' ' -f1)"
if [ "$ACTUAL" != "$VENDORS_SHA256" ]; then
  echo "Контрольная сумма плагина не совпала: $ACTUAL" >&2
  rm -f "$ZIP"
  exit 1
fi

TMP="$(mktemp -d)"
unzip -q "$ZIP" -d "$TMP"
rm -rf "$DEST"
mkdir -p "$ROOT/addons"
mv "$TMP/asset/addons/godotopenxrvendors" "$DEST"
rm -rf "$TMP"
echo "$VENDORS_VERSION" > "$DEST/.version"
echo "godotopenxrvendors $VENDORS_VERSION установлен в $DEST"
