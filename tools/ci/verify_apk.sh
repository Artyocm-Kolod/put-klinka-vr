#!/usr/bin/env bash
# Проверка собранного APK: подпись постоянным ключом, манифест под Quest 3,
# отсутствие лишних разрешений (камера/passthrough, трекинг рук, глаз и т. п.).
#   tools/ci/verify_apk.sh <apk> [ожидаемый_sha256_сертификата]
set -euo pipefail
APK="${1:?apk}"
# отпечаток можно дать с двоеточиями или без, в любом регистре
EXPECTED_CERT=$(echo "${2:-}" | tr -d ':' | tr '[:upper:]' '[:lower:]')
BT=$(ls -d "${ANDROID_HOME}"/build-tools/* | sort -V | tail -1)
AAPT2="${BT}/aapt2"
APKSIGNER="${BT}/apksigner"

echo "== Подпись"
CERTS=$("${APKSIGNER}" verify --print-certs "${APK}")
echo "${CERTS}" | grep -E "Signer #1 certificate (DN|SHA-256)"
if [ -n "${EXPECTED_CERT}" ]; then
  echo "${CERTS}" | grep -qi "SHA-256 digest: ${EXPECTED_CERT}" || { echo "ОШИБКА: подпись не тем ключом"; exit 1; }
fi

echo "== Манифест"
BADGING=$("${AAPT2}" dump badging "${APK}")
echo "${BADGING}" | grep -E "^package:|^application-label:|^targetSdkVersion|^native-code|uses-permission" || true
echo "${BADGING}" | grep -q "application-label:'Путь клинка'" || { echo "ОШИБКА: название"; exit 1; }
echo "${BADGING}" | grep -q "native-code: 'arm64-v8a'" || { echo "ОШИБКА: нет arm64"; exit 1; }

MANIFEST=$("${AAPT2}" dump xmltree --file AndroidManifest.xml "${APK}")
for must in "com.oculus.intent.category.VR" "com.oculus.supportedDevices" "quest3"; do
  echo "${MANIFEST}" | grep -q "${must}" || { echo "ОШИБКА: в манифесте нет ${must}"; exit 1; }
done
for bad in "android.permission.CAMERA" "com.oculus.permission.HAND_TRACKING" "oculus.software.handtracking" \
           "com.oculus.feature.PASSTHROUGH" "EYE_TRACKING" "FACE_TRACKING" "BODY_TRACKING" \
           "android.permission.RECORD_AUDIO" "android.permission.INTERNET"; do
  if echo "${MANIFEST}" | grep -q "${bad}"; then
    echo "ОШИБКА: лишнее в манифесте: ${bad}"; exit 1
  fi
done
echo "APK в порядке: $(du -h "${APK}" | cut -f1)"
