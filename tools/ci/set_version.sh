#!/usr/bin/env bash
# Проставляет версию сборки в project.godot и export_presets.cfg.
#   tools/ci/set_version.sh <номер_сборки>
# versionCode = 100 + номер (растёт с каждой сборкой, APK ставится поверх),
# versionName = <мажор>.<минор из project.godot>.<номер>.
set -euo pipefail
BUILD="${1:?номер сборки}"
BASE=$(sed -n 's/^config\/version="\([0-9]*\.[0-9]*\).*"/\1/p' project.godot)
NAME="${BASE}.${BUILD}"
CODE=$((100 + BUILD))
sed -i.bak "s/^config\/version=.*/config\/version=\"${NAME}\"/" project.godot
sed -i.bak "s/^version\/code=.*/version\/code=${CODE}/; s/^version\/name=.*/version\/name=\"${NAME}\"/" export_presets.cfg
rm -f project.godot.bak export_presets.cfg.bak
echo "version_name=${NAME}"
echo "version_code=${CODE}"
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "name=${NAME}" >> "${GITHUB_OUTPUT}"
  echo "code=${CODE}" >> "${GITHUB_OUTPUT}"
fi
