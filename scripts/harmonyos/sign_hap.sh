#!/usr/bin/env bash
# Sign an unsigned HarmonyOS HAP with AppGallery Connect material.
#
#   HARMONYOS_KEYSTORE_PASSWORD='...' \
#   HARMONYOS_KEY_PASSWORD='...' \
#   scripts/harmonyos/sign_hap.sh \
#     entry-default-unsigned.hap harmony.p12 harmony.cer harmony.p7b debugKey
#
# Optional sixth argument: output path (default: <input>-signed.hap).
# Locate hap-sign-tool.jar with HAP_SIGN_TOOL, DEVECO_SDK_HOME, OHOS_SDK_HOME
# or COMMANDLINE_TOOL_DIR. Passwords are read from the environment only.
set -euo pipefail

if [ "$#" -lt 5 ]; then
  sed -n '2,9p' "$0"
  exit 2
fi

IN_HAP=$1
KEYSTORE=$2
CERT=$3
PROFILE=$4
KEY_ALIAS=$5
OUT_HAP=${6:-"${IN_HAP%.hap}-signed.hap"}
SIGN_ALG=${HARMONYOS_SIGN_ALG:-SHA256withECDSA}

: "${HARMONYOS_KEYSTORE_PASSWORD:?set HARMONYOS_KEYSTORE_PASSWORD}"
KEY_PWD=${HARMONYOS_KEY_PASSWORD:-$HARMONYOS_KEYSTORE_PASSWORD}

for file in "$IN_HAP" "$KEYSTORE" "$CERT" "$PROFILE"; do
  if [ ! -f "$file" ]; then
    echo "Missing file: $file" >&2
    exit 1
  fi
done

TOOL=${HAP_SIGN_TOOL:-}
if [ -z "$TOOL" ]; then
  for root in "${DEVECO_SDK_HOME:-}" "${OHOS_SDK_HOME:-}" "${COMMANDLINE_TOOL_DIR:-}"; do
    [ -n "$root" ] || continue
    TOOL=$(find "$root" -name hap-sign-tool.jar -print -quit 2>/dev/null || true)
    [ -n "$TOOL" ] && break
  done
fi
if [ -z "$TOOL" ] || [ ! -f "$TOOL" ]; then
  echo "hap-sign-tool.jar not found; set HAP_SIGN_TOOL" >&2
  exit 1
fi

java -jar "$TOOL" sign-app \
  -mode localSign \
  -keystoreFile "$KEYSTORE" \
  -keystorePwd "$HARMONYOS_KEYSTORE_PASSWORD" \
  -keyAlias "$KEY_ALIAS" \
  -keyPwd "$KEY_PWD" \
  -signAlg "$SIGN_ALG" \
  -profileFile "$PROFILE" \
  -appCertFile "$CERT" \
  -inFile "$IN_HAP" \
  -outFile "$OUT_HAP"

ls -lh "$OUT_HAP"
echo "Signed HAP: $OUT_HAP"
