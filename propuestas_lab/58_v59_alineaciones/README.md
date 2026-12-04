# V5.9 · Corrección 06 · Alineaciones preguardadas

Candidata para Supabase LAB `wgeziptdoabyicufnrfk`. Requiere autorización expresa. La única transacción de instalación es [SWL-V59-Alineaciones-transaccion-LAB.sql](SWL-V59-Alineaciones-transaccion-LAB.sql), con SHA-256 `071c17ed7b26a1417bc5d05e71054ebdb8a5b70e6155afe956d87e2329a5d586`.

## Alcance y controles

- La RPC comprueba `auth.uid()` y `swl_can_manage_roster` para cada lectura y mutación. La tabla privada usa RLS y carece de permisos de cliente. La RPC tiene `search_path` vacío y solo concede acceso al rol cliente autenticado.
- Cada equipo tiene estado y revisión independientes. Las mutaciones adquieren un bloqueo sobre el registro del equipo y comparan la revisión. Una actualización obsoleta se rechaza antes de escribir.
- Las instantáneas nuevas validan roster activo, 9–13 bateadores únicos, defensa completa y configuración del abridor y DH. Los nombres deportivos de la plantilla permiten identificar a quienes ya salieron del roster. Flutter marca incompatibilidades y el guardado de partido sigue usando `swl_v56_save_lineup` y sus reglas.
- La última utilizada se lee de la alineación confirmada más recientemente en otro partido iniciado o terminado del equipo. Puede reflejar las sustituciones que ya estén confirmadas en ese partido. Se excluye el encuentro actual y no se crea una copia adicional del historial.
- No se escribe en tablas deportivas vigentes ni se crean plantillas de ejemplo. La instalación depende de las tablas y columnas comprobadas en el primer bloque de la transacción y del control de autorización instalado.

## Ensayo aislado

Se ejecutó [ensayo.mjs](ensayo.mjs) con PGlite 0.4.3 y PostgreSQL 17.5. Puede reproducirse con `node ensayo.mjs /ruta/absoluta/a/@electric-sql/pglite/dist/index.js`. Las operaciones actuaron contra un esquema sintético desechable, sin credenciales ni conexión a LAB.

Pasaron CRUD, varias plantillas, duplicación, predeterminada, última utilizada, dos configuraciones de pitcher, DH, turnos 12 y 13, permisos de roles, dos escrituras con la misma revisión, revocación de la elegibilidad al salir del roster, conservación de la plantilla anterior y persistencia después de cerrar y reabrir el motor. Se comparó el contenido de partidos y alineaciones antes de instalar y después de revertir. Queda pendiente la prueba en dos dispositivos autorizados conectados a LAB después de la instalación.

## Instalación y reversión

Una vez autorizada, confirmar el proyecto y SHA-256. Tomar una línea base de partidos, jugadas y alineaciones, incluidos SWL-192233 y SWL-044847. Aplicar la transacción completa y confirmar por una lectura independiente la existencia de los objetos, permisos y conservación de los datos. Cualquier fallo previo al COMMIT invalida la instalación.

La [reversión](SWL-V59-Alineaciones-reversion-LAB.sql), SHA-256 `3162a89a99e5aff2d577c7bce07359d6fafd8ae3b623d5492b00c4b29cb5b77a`, requiere autorización propia. Revoca y retira la RPC y archiva la tabla privada conservando su contenido. Después de revertir se comprueba que la RPC ya no es accesible y que las huellas deportivas y el archivo coinciden. Una restauración posterior requiere una nueva transacción aprobada que recupere los datos archivados.
