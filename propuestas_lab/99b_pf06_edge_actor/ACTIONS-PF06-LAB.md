# PF-06 · Piloto manual en GitHub Actions

El workflow usa únicamente LAB `wgeziptdoabyicufnrfk` y corre exclusivamente si se selecciona `pruebas-de-V5.9`. El runner de provisión se obtiene del commit autorizado `c19e68568233982134482b9d512de7fc0f05595e` y se valida su SHA-256. El despliegue de `swl-document-edge` usa exclusivamente `f5d1639c4eaeee81ea6b44dcce97b86aa1d08ed9`. No incluye tareas de Android.

## Vinculación desde GitHub

En **Settings → Environments**, abrir o crear **PF06-LAB** y permitir únicamente la rama `pruebas-de-V5.9`. En **Environment secrets**, añadir los cuatro valores custodiados:

| Nombre | Contenido |
|---|---|
| `SWL_LAB_ADMIN_DSN` | DSN administrativo existente, directo al host `db.wgeziptdoabyicufnrfk.supabase.co`, puerto 5432, base `postgres` y usuario `postgres`. |
| `SWL_LAB_MANAGEMENT_TOKEN` | Token autorizado para leer, escribir y eliminar secretos y desplegar Edge en LAB. |
| `SWL_PF06_SYNTHETIC_FIXTURE` | JSON con `publishable_key`, UUID `team`, `other_team`, `player`, y objetos `manager` y `outsider` con `email` y `password`. Usar exclusivamente cuentas Auth sintéticas existentes con prefijo `pf06-synth-` y dominio `example.invalid`, equipos con nombre de prefijo `PF06-SYNTH-` y un pelotero de primer nombre `PF06-SYNTH`. Debe estar en el roster del equipo de prueba, sin documentos de equipo ni consentimientos activos. El mánager gestiona solo el equipo de prueba entre ambos equipos y la otra cuenta no tiene acceso a ese equipo. |
| `SWL_PF06_CUSTODY_URLS` | JSON con `put` y `get`, URLs HTTPS temporales a un objeto nuevo de la custodia externa. El almacén debe soportar `If-None-Match: *` para impedir la sustitución de un respaldo. Usar un objeto distinto por ejecución. |

El runner dedicado necesita la etiqueta `swl-pf06-lab`, Python con psycopg 3, Node, OpenSSL, CLI de Supabase con `functions deploy --use-api`, conexión directa con TLS verificable y acceso al almacén externo. El custodio monta su identidad RSA privada en `/run/swl-pf06/custodian.pem` en el runner, fuera de GitHub. Si falta un insumo o el fixture no cumple, el preflight aborta antes de activar el rol. No usar una cuenta real como fixture. Las asignaciones de prueba y el fixture deben existir previamente; el workflow no crea usuarios, equipos ni rosters.

## Ejecución y revocación

En **Actions → PF-06 · Piloto sintético V5.9 LAB → Run workflow**, seleccionar `pruebas-de-V5.9`. GitHub exige que el workflow exista en la rama predeterminada para habilitar la ejecución manual. Esta propuesta solo incorpora el archivo en la rama de pruebas. Si todavía no está registrado en la rama predeterminada `main`, ese registro requiere una decisión separada. La condición de rama bloquea ambos trabajos en `main`.

El ensayo almacena y relee el respaldo cifrado fuera de GitHub antes de provisionar. Prueba el Edge desplegado con sesiones reales de usuarios sintéticos: autenticación, permisos, rechazo de las RPC antiguas, consentimiento, aislamiento, cifrado y descifrado, auditoría y revocación. Comprueba también que equipos y rosters del fixture coincidan y que el cron registre una ejecución posterior. Esta última comprobación no acredita entrega push en un dispositivo.

La limpieza revoca solo los consentimientos de la ejecución, devuelve el rol a NOLOGIN, anula su contraseña, cierra las sesiones y elimina los dos secretos temporales. Un trabajo separado comprueba ese estado y reintenta la limpieza si hace falta. Se conservan como evidencia el sobre sintético cifrado, la auditoría y el respaldo externo. Un próximo piloto necesita otro fixture documental vacío. El límite de 24 horas reduce el impacto si se pierde el runner. GitHub no puede garantizar trabajos de revocación tras una interrupción total o una cancelación forzada. En ese caso, el operador de LAB debe corroborar la limpieza y usar el modo autorizado del runner si quedó pendiente.

No se generan artefactos de GitHub Actions. El proceso confirma solo resultados de pruebas y la huella del respaldo cifrado.
