#!/usr/bin/env bash
set -euo pipefail

apk=$1
expected=${2,,}
expected=${expected//:/}

if [[ ! $expected =~ ^[0-9a-f]{64}$ ]]; then
  echo 'Configura SWL_LAB_SIGNING_CERT_SHA256 con la huella SHA-256 del certificado LAB.' >&2
  exit 1
fi

report=$("$3" verify --print-certs "$apk")
actual=$(awk '/certificate SHA-256 digest:/ {print tolower($NF)}' <<< "$report" | sort -u)
if [[ $actual != "$expected" ]]; then
  echo 'El certificado de la APK no coincide con la firma persistente de LAB.' >&2
  exit 1
fi
printf '%s\n' "$actual"
