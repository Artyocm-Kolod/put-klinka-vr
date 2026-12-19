#!/usr/bin/env bash
# Настройки редактора Godot для экспорта под Android: пути к SDK и JDK,
# отладочный ключ (Godot требует его даже для release-экспорта).
#
#   tools/ci/configure_android.sh <папка_godot>   (ANDROID_HOME и JAVA_HOME заданы)
set -euo pipefail

DEST="${1:?папка godot}"
: "${ANDROID_HOME:?}"
: "${JAVA_HOME:?}"
VERSION="${GODOT_VERSION:-4.8}"
DATA="${DEST}/editor_data"
mkdir -p "${DATA}/keystores"
KS="${DATA}/keystores/debug.keystore"
if [ ! -f "${KS}" ]; then
  "${JAVA_HOME}/bin/keytool" -genkeypair -v -keystore "${KS}" -storepass android -keypass android \
    -alias androiddebugkey -dname "CN=Android Debug,O=Android,C=US" -keyalg RSA -keysize 2048 \
    -validity 10000 -storetype PKCS12 >/dev/null 2>&1
fi
cat > "${DATA}/editor_settings-${VERSION}.tres" <<SETTINGS
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "${ANDROID_HOME}"
export/android/java_sdk_path = "${JAVA_HOME}"
export/android/debug_keystore = "${KS}"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
SETTINGS
echo "Настройки Android записаны в ${DATA}/editor_settings-${VERSION}.tres"
