# SWL V5.9 · Inscripción temporal TOTP de operador B

Proyecto único LAB `wgeziptdoabyicufnrfk`. Rama `pruebas-de-V5.9`. Cuenta B `555553de-0a0d-43bb-a9d5-41b89bae035f`.

La RPC existente conserva sus permisos, su verificación de sesión vigente AAL1 y las vías actuales de Publicidad y Estadios. Agrega una vía de inscripción exclusivamente para B durante 24 horas desde la instalación. Un disparador acotado a esa cuenta registra el consumo en la misma transacción en que Supabase Auth verifica su TOTP. Quitar el factor después no reactiva la autorización. La tabla de control tiene RLS y carece de permisos de aplicación. El cambio no ejecuta operaciones administrativas, no designa operadores y no cambia los requisitos AAL2.

## Instalación y comprobación

1. Fijar el commit que contiene este directorio y cotejar proyecto, rama y SHA-256 con `sha256sum -c SHA256.txt`. Autorizar exclusivamente `instalacion.sql` en LAB. El plazo de 24 horas empieza al instalar; coordinar el turno de B antes del COMMIT.
2. Confirmar que B sigue activa y sin factor TOTP, que A conserva su factor, que el instalador tiene permisos de bloqueo y TRIGGER sobre `auth.mfa_factors` y que el cuerpo publicado de la RPC coincide con la huella incorporada. Ejecutar el archivo exacto completo en una sola transacción.
3. Desde una sesión independiente verificar la tabla, el disparador, una sola fila de B, vencimiento y consumo nulo. Cotejar las ACL de la RPC, roles de ambos usuarios y el factor de A sin leer semillas de autenticador.
4. B inicia sesión AAL1 en el portal, inscribe el autenticador y confirma su código. Comprobar AAL2 y consumo persistido. Confirmar que Publicidad, Estadios y retiro administrativo siguen inaccesibles para B en ausencia de designaciones. Comprobar que A conserva su factor y acceso previo. Registrar solo los resultados y el vencimiento, sin código, semilla, QR ni token.

## Reversión

Requiere autorización independiente del archivo `reversion.sql` y su SHA-256. El archivo verifica la versión instalada y que el disparador sea la única dependencia de la función consumidora. Revierte la RPC al cuerpo original, elimina ese disparador por dependencia y retira la tabla temporal. Conserva los factores de Auth, incluso el TOTP de B si ya se verificó, y ningún permiso de módulo se modifica. Cotejar desde otra sesión la huella original de la RPC, la ausencia de los objetos temporales y los factores.

## Ensayo aislado

Ejecutar `node ensayo.mjs` con `@electric-sql/pglite@0.4.3` disponible en el entorno de pruebas. PostgreSQL 17.5 aprobó instalación, permisos de tabla, preservación de la vía existente de A, restricción a B con sesión vigente AAL1, vencimiento, consumo atómico al verificar, denegación luego de eliminar el factor y reversión con un factor verificado preservado. Se modeló al instalador como rol no superusuario, con TRIGGER y sin propiedad sobre la tabla Auth. El ensayo adapta solo el nombre del instalador para la prueba y simula el cambio de estado hecho por Supabase Auth. La inscripción real en LAB queda pendiente de autorización.

## PF-06

Se confirmó por lectura que `swl_pf99_edge` sigue en NOLOGIN y que LAB mantiene registro DDL y seguimiento de utilidades. El endpoint publicado de rotación de contraseña del proyecto carece de selector para el rol dedicado. Antes del alta se requiere confirmación de Supabase de un canal automatizable para ese rol y un ensayo con marcadores sintéticos que cubra éxito, error, estadísticas y trazas. La custodia sintética ya pasó. La custodia operativa requiere custodio y almacén designados. Sin generación de credenciales reales, secretos o despliegue.
