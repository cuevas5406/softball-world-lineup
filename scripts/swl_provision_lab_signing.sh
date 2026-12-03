#!/usr/bin/env bash
# Run on the owner's trusted machine, outside any Git checkout.
set +x
set -euo pipefail
umask 077

repo=cuevas5406/softball-world-lineup
[[ $# == 2 ]] || { echo "Uso: $0 DIRECTORIO_PRIVADO DIRECTORIO_RESPALDO_PRIVADO" >&2; exit 2; }
for tool in gh keytool git base64 sha256sum; do command -v "$tool" >/dev/null; done
[[ -d $1 && -d $2 ]] || { echo 'Crea primero los dos directorios privados.' >&2; exit 2; }
for dir in "$1" "$2"; do
  if git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo 'El almacén y su respaldo deben estar fuera de Git.' >&2
    exit 2
  fi
done
[[ ! "$1" -ef "$2" ]] || { echo 'Usa un directorio de respaldo distinto.' >&2; exit 2; }
store=$1/swl-lab.p12
backup=$2/swl-lab.p12
alias=swl-lab
gh auth status
existing_pin=$(gh variable list --repo "$repo" --json name,value --jq '.[] | select(.name == "SWL_LAB_SIGNING_CERT_SHA256") | .value')
existing_secret=$(gh secret list --repo "$repo" --json name --jq '.[] | select(.name == "SWL_LAB_SIGNING_KEYSTORE_BASE64") | .name')

read -rsp 'Contraseña del almacén LAB (guárdala en tu gestor de contraseñas): ' SWL_PROVISION_PASSWORD
printf '\n'
export SWL_PROVISION_PASSWORD
if [[ ! -f $store ]]; then
  [[ -z $existing_pin && -z $existing_secret && ! -e $backup ]] || {
    echo 'Ya existe una identidad LAB. Recupera el almacén existente antes de continuar.' >&2
    exit 1
  }
  [[ ${#SWL_PROVISION_PASSWORD} -ge 20 ]] || { echo 'Usa al menos 20 caracteres.' >&2; exit 2; }
  read -rsp 'Repite la contraseña: ' confirm
  printf '\n'
  [[ $confirm == "$SWL_PROVISION_PASSWORD" ]] || exit 2
  unset confirm
  keytool -genkeypair -storetype PKCS12 -keystore "$store" -alias "$alias" \
    -keyalg RSA -keysize 3072 -validity 10950 -dname 'CN=Softball World Lineup LAB' \
    -storepass:env SWL_PROVISION_PASSWORD -keypass:env SWL_PROVISION_PASSWORD
fi
pin=$(keytool -exportcert -keystore "$store" -alias "$alias" \
  -storepass:env SWL_PROVISION_PASSWORD | sha256sum | awk '{print $1}')
if [[ -n $existing_pin ]]; then
  normalized=${existing_pin,,}
  [[ ${normalized//:/} == "$pin" ]] || { echo 'El certificado LAB configurado es distinto.' >&2; exit 1; }
elif [[ -n $existing_secret ]]; then
  echo 'Ya hay un secreto LAB sin huella registrada. Verifica su certificado antes de cambiarlo.' >&2
  exit 1
fi
if [[ ! -e $backup ]]; then
  (set -o noclobber; cat "$store" > "$backup")
fi
cmp -s "$store" "$backup" || { echo 'El respaldo no coincide con el almacén.' >&2; exit 1; }

# Pin first: a partial upload can be retried with this same key.
gh variable set SWL_LAB_SIGNING_CERT_SHA256 --repo "$repo" --body "$pin"
base64 -w0 "$store" | gh secret set SWL_LAB_SIGNING_KEYSTORE_BASE64 --repo "$repo"
printf '%s' "$SWL_PROVISION_PASSWORD" | gh secret set SWL_LAB_SIGNING_STORE_PASSWORD --repo "$repo"
printf '%s' "$SWL_PROVISION_PASSWORD" | gh secret set SWL_LAB_SIGNING_KEY_PASSWORD --repo "$repo"
printf '%s' "$alias" | gh secret set SWL_LAB_SIGNING_KEY_ALIAS --repo "$repo"
unset SWL_PROVISION_PASSWORD
printf 'Firma LAB configurada. SHA-256 público: %s\n' "$pin"
