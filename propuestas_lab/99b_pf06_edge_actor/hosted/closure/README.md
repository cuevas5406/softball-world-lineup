# PF-06 · Paquete de cierre LAB sin contratar servicios

Base: `9e9f0ef9324d475ec20dfa6c3a03a4d21b99abe4`. Se reutiliza la conexión autorizada del run 49447243911 y la CA fijada de Supabase. El worker Edge permanece fijado en `f5d1639c4eaeee81ea6b44dcce97b86aa1d08ed9`.

## Custodia principal sin AWS nuevo

Un operador custodio usa un entorno que ya controla con OpenSSL y una identidad RSA existente o creada localmente. Ejecuta el ayudante `swl_pf06_offline_custody.py` con esa identidad y un directorio privado nuevo. Genera una clave documental aleatoria, cifra el respaldo con RSA-OAEP SHA-256, recupera la clave y firma un recibo que vincula la huella de la clave, la del respaldo y el proyecto. El respaldo cifrado y la identidad RSA privada se guardan fuera de LAB y de GitHub. Nunca se sube un artefacto de credenciales.

El custodio introduce directamente en el secreto protegido **PF06-LAB** `SWL_PF06_OFFLINE_DOCUMENT_KEY` el contenido de la copia temporal `document-key.secret`, sin transmitirla por chat. Después la elimina de su entorno y, al finalizar la ventana, retira ese único secreto de transferencia. Configura el recibo firmado en `SWL_PF06_OFFLINE_RECEIPT` y la clave RSA pública en base64 en `SWL_PF06_CUSTODIAN_PUBLIC_PEM_B64`. El arquitecto aprueba la huella SHA-256 del PEM público, que queda fijada en `SWL_PF06_CUSTODIAN_PUBLIC_SHA256`. El runner valida firma, proyecto y clave antes de activar LOGIN. La custodia independiente del archivo y la firma real todavía requieren un custodio identificado. El arquitecto puede aprobar desde el teléfono. No necesita introducir la clave ni operar OpenSSL.

El mecanismo previo S3/KMS sigue opcional si ya existe. Si falta un custodio o su recibo, abortar antes de iniciar. No contratar ni habilitar servicios de pago. El secreto de transferencia aloja temporalmente la clave documental bajo protección de PF06-LAB. La autorización debe incluir esa transferencia temporal y su retirada.

## Alta sintética automatizada

Cuando el manifiesto previo no existe, el candidato usa el token de gestión LAB ya configurado para consultar las claves existentes del proyecto. Exige que ese token ya pueda leer las claves y que la clave Auth Admin existente sea utilizable; no crea claves ni amplía permisos. Usa la clave administrativa en memoria para confirmar solo las dos cuentas sintéticas fijadas. Genera contraseñas aleatorias en memoria, aplica `fixture.sql` por su hash y utiliza el manifiesto únicamente durante el mismo proceso. Al desplegar Edge no propaga las contraseñas ni el DSN administrativo al proceso de la CLI.

Un fixture o una cuenta preexistente provoca rechazo antes de mutar. Un alta interrumpida se concilia por UUID y cuenta sintética antes de reintentar, sin borrados automáticos. El SQL crea dos equipos autorizados, un pelotero, un roster y el vínculo de mánager del primer equipo; no interviene equipos ni usuarios existentes. El registro consume dos códigos de equipo de la secuencia normal. Solo después de verificar custodia y fixture el ejecutor puede activar el rol temporal.

## Autorización definitiva única

> Autorizo exclusivamente en Supabase LAB `wgeziptdoabyicufnrfk` los archivos exactos de `SHA256.txt` de este paquete. Autorizo usar el token LAB existente para leer exclusivamente las claves necesarias para Auth, crear solo las dos cuentas sintéticas `pf06-synth-manager-v59@example.invalid` y `pf06-synth-observer-v59@example.invalid` y ejecutar `fixture.sql` con su SHA-256 fijado. No autorizo crear claves de API ni ampliar los permisos del token.
>
> Autorizo los dos YAML candidatos para la misma ruta `.github/workflows/pf06-lab.yml`, uno en `pruebas-de-V5.9` y el otro como registro inerte en `main`. Autorizo el modo manual `hosted-pilot`, con Session pooler y TLS verify-full, y el despliegue exclusivo del commit Edge indicado en este paquete. Autorizo usar la custodia offline descrita con un custodio y huella pública aprobados, la transferencia temporal de la clave a PF06-LAB y la retirada posterior de ese secreto por el custodio.
>
> Se mantienen los límites de la autorización anterior: documentos sintéticos, rol de privilegios mínimos con vigencia máxima de 24 horas, riesgo SCRAM residual exclusivamente en LAB y limpieza con verificación independiente. No autorizo contratos, compras, producción, cambios a la contraseña principal, datos reales, APK ni V6.0.

Después de aprobar, solo iniciar tras tener a mano un recibo firmado válido y un token que ya pueda actuar en Auth. Los YAML siguen inactivos como archivos de propuesta. Las pruebas con dobles verificaron alcance de Auth y bloqueo en caso de registros previos; la preparación offline se ensayó con un par RSA desechable y se rechazaron clave alterada y huella ajena. No se probaron estas mutaciones en LAB.

## PF-20 independiente

La autorización ya existe. Para ejecutar el ensayo real hacen falta el cliente LAB con un mánager de pruebas capaz de crear el único reto sintético y las sesiones reales AAL2 de A y B en Backoffice. Una vez disponibles, la prueba puede hacerse sin la preparación o ejecución de PF-06. No abrir otras correcciones, designar por adelantado ni utilizar los seis retos existentes.
