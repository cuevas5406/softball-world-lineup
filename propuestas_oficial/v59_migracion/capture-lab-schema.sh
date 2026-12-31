#!/usr/bin/env bash
# Exportación exclusivamente de lectura. No restaura, no instala ni despliega.
set -euo pipefail
umask 077
lab=wgeziptdoabyicufnrfk
[[ $# == 1 ]] || { echo 'Uso: capture-lab-schema.sh DIRECTORIO_PRIVADO_NUEVO' >&2; exit 2; }
: "${PGHOST:?Falta el host LAB}" "${PGUSER:?Falta el usuario LAB}"
[[ "${PGPORT:-5432}" == 5432 ]] || { echo 'Solo conexión directa o pooler de sesión.' >&2; exit 2; }
case "$PGHOST" in
  "db.$lab.supabase.co") ;;
  *.pooler.supabase.com) [[ "$PGHOST" =~ ^[a-zA-Z0-9-]+[.]pooler[.]supabase[.]com$ && "$PGUSER" =~ ^[a-zA-Z0-9_]+[.]$lab$ ]] || { echo 'Host o usuario de pooler no corresponde a LAB.' >&2; exit 2; };;
  *) echo 'Host rechazado: solo LAB.' >&2; exit 2;;
esac
[[ "${PGDATABASE:-postgres}" == postgres ]] || { echo 'Base no permitida.' >&2; exit 2; }
unset PGHOSTADDR PGSERVICE PGSERVICEFILE
export PGDATABASE=postgres PGPORT=5432 PGSSLMODE=verify-full PGCONNECT_TIMEOUT=15
export PGOPTIONS='-c default_transaction_read_only=on -c statement_timeout=120000'
for bin in pg_dump pg_restore psql sha256sum; do command -v "$bin" >/dev/null || { echo "Falta $bin" >&2; exit 2; }; done
pg_dump --version | grep -Eq 'PostgreSQL\) 17\.' || { echo 'Se requiere pg_dump 17.x' >&2; exit 2; }
out=$1
parent=$(dirname -- "$out")
[[ -d "$parent" ]] || { echo 'El directorio padre debe existir.' >&2; exit 2; }
if command -v git >/dev/null && git -C "$parent" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo 'No exportar dentro de un repositorio Git.' >&2; exit 2
fi
[[ ! -e "$out" ]] || { echo 'El directorio debe ser nuevo.' >&2; exit 2; }
mkdir -m 700 -- "$out"
[[ "$(psql -X -w -Atq -v ON_ERROR_STOP=1 -c 'SHOW transaction_read_only')" == on ]] || { echo 'La sesión no es de solo lectura.' >&2; exit 2; }
pg_dump -w --format=custom --schema-only --schema=public --schema=swl_private --no-large-objects --file="$out/schema.dump"
pg_restore --list "$out/schema.dump" > "$out/schema.toc"
if grep -Eq '^[0-9]+;[^;]*(TABLE DATA|SEQUENCE SET|BLOBS?|LARGE OBJECT)' "$out/schema.toc"; then
  echo 'Se detectó una entrada de datos no autorizada; no distribuir.' >&2; exit 1
fi
# Solo materializa texto local para inspección; no usa --dbname ni restaura.
pg_restore --file="$out/schema-review.sql" "$out/schema.dump"
# Catálogo separado; no exporta team_id, actor_id, datos de cuentas ni imágenes.
psql -X -w -q -v ON_ERROR_STOP=1 -c "\\copy (SELECT s.id,s.name,s.province,s.municipality,s.sector,s.address,s.latitude,s.longitude,s.approved,EXISTS(SELECT 1 FROM swl_private.pf_stadium_picture p WHERE p.stadium_id=s.id) AS has_stored_photo FROM swl_private.pf_stadium s WHERE NOT EXISTS(SELECT 1 FROM swl_private.pf91_stadium_merge m WHERE m.source_id=s.id) ORDER BY s.id) TO STDOUT WITH CSV HEADER" > "$out/stadiums-private.csv"
# Los contratos especiales de schemas administrados se inventarían sin datos ni cuerpos.
psql -X -w -q -v ON_ERROR_STOP=1 -c "\\copy (SELECT schemaname,tablename,policyname,permissive,roles,cmd FROM pg_policies WHERE schemaname IN ('storage','auth') ORDER BY schemaname,tablename,policyname) TO STDOUT WITH CSV HEADER" > "$out/managed-policies-inventory.csv"
psql -X -w -q -v ON_ERROR_STOP=1 -c "\\copy (SELECT n.nspname AS schema,c.relname AS relation,t.tgname AS trigger,p.proname AS function FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace JOIN pg_proc p ON p.oid=t.tgfoid WHERE n.nspname IN ('auth','storage') AND NOT t.tgisinternal ORDER BY 1,2,3) TO STDOUT WITH CSV HEADER" > "$out/managed-triggers-inventory.csv"
psql -X -w -q -v ON_ERROR_STOP=1 -c "\\copy (SELECT schemaname,tablename,pubname FROM pg_publication_tables WHERE pubname='supabase_realtime' ORDER BY 1,2) TO STDOUT WITH CSV HEADER" > "$out/realtime-inventory.csv"
(
  cd "$out"
  sha256sum schema.dump schema.toc schema-review.sql stadiums-private.csv managed-policies-inventory.csv managed-triggers-inventory.csv realtime-inventory.csv > SHA256SUMS
)
echo 'Captura privada terminada; NO aprobar ni publicar sin revisión independiente.'
