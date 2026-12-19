#!/usr/bin/env bash
# Ставит Godot (Linux x86_64) в автономном режиме (self-contained) и, по флагу
# --templates, Android-шаблоны экспорта. Файлы сверяются с SHA512-SUMS.txt
# из официального релиза на GitHub.
#
#   tools/ci/install_godot.sh <папка> [--templates]
set -euo pipefail

DEST="${1:?папка установки}"
WITH_TEMPLATES="${2:-}"
VERSION="${GODOT_VERSION:-4.8}"
TAG="${VERSION}-stable"
BASE="https://github.com/godotengine/godot/releases/download/${TAG}"
BIN_ZIP="Godot_v${TAG}_linux.x86_64.zip"
TPZ="Godot_v${TAG}_export_templates.tpz"
TPL_DIR="${DEST}/editor_data/export_templates/${VERSION}.stable"

mkdir -p "${DEST}/dl"
cd "${DEST}/dl"
curl -fsSL -o SHA512-SUMS.txt "${BASE}/SHA512-SUMS.txt"

fetch() {
  local name="$1"
  if [ ! -f "${name}" ] || ! grep " ${name}\$" SHA512-SUMS.txt | sha512sum -c --quiet - 2>/dev/null; then
    curl -fsSL --retry 3 -o "${name}" "${BASE}/${name}"
  fi
  grep " ${name}\$" SHA512-SUMS.txt | sha512sum -c -
}

if [ ! -x "${DEST}/godot" ]; then
  fetch "${BIN_ZIP}"
  unzip -o -q "${BIN_ZIP}" -d "${DEST}"
  mv "${DEST}/Godot_v${TAG}_linux.x86_64" "${DEST}/godot"
  chmod +x "${DEST}/godot"
fi
# автономный режим: настройки и шаблоны — в DEST/editor_data
touch "${DEST}/._sc_"
mkdir -p "${DEST}/editor_data"

if [ "${WITH_TEMPLATES}" = "--templates" ] && [ ! -f "${TPL_DIR}/android_source.zip" ]; then
  fetch "${TPZ}"
  mkdir -p "${TPL_DIR}"
  unzip -o -q -j "${TPZ}" \
    templates/android_source.zip templates/android_release.apk templates/android_debug.apk templates/version.txt \
    -d "${TPL_DIR}"
  rm -f "${TPZ}"
fi
"${DEST}/godot" --version
