# PF-06 · Evaluación y preparación para GitHub-hosted

## Conectividad

Supabase Free ofrece Supavisor en modo sesión por IPv4. El host exacto sale del panel **Connect → Session pooler** de LAB. Usar puerto 5432, usuario administrativo `postgres.wgeziptdoabyicufnrfk` y libpq con `sslmode=verify-full` y las CA del sistema. El preflight de solo lectura usa `ubuntu-24.04`, valida host, usuario, base, TLS y presencia de SQL 99B. También comprueba que el rol dedicado sigue en NOLOGIN. El puerto 6543 y el DSN de cualquier otro proyecto se rechazan.

Para el preflight basta vincular en el entorno Github `PF06-LAB` el secreto `SWL_LAB_POOLER_ADMIN_DSN` y la variable `SWL_LAB_POOLER_HOST` desde el panel. Seleccionar el modo `hosted-preflight`. El modo `dedicated-pilot` conserva el procedimiento previamente autorizado. El preflight no puede habilitar LOGIN, provisionar secretos ni desplegar Edge.

Para migrar el piloto completo al pooler hay que revisar y autorizar el cambio del runner aprobado: su SHA-256 actual fija la ruta directa IPv6. La nueva implementación tendrá que probar la conexión real como `swl_pf99_edge.wgeziptdoabyicufnrfk`, los permisos y el funcionamiento del bloqueo de sesión, y comprobar revocación y cierre de conexiones a través del pooler. El worker autorizado ya acepta el nombre del rol con el sufijo LAB y el host Supavisor, por lo que se conserva el commit de Edge. Cualquier fallo de TLS o del certificado debe interrumpir el procedimiento.

## Custodia externa sin servidor Linux

La opción preparada usa un bucket privado de S3 y una clave asimétrica RSA de AWS KMS, con OIDC desde el entorno `PF06-LAB`. La clave privada permanece en KMS. El módulo candidato genera la clave documental en memoria, guarda el sobre RSA-OAEP SHA-256 con creación exclusiva, lee esos bytes desde el almacén y comprueba la recuperación con KMS. No escribe material claro en el almacenamiento, no retorna la clave en una salida de Actions y no requiere claves AWS estáticas. La política OIDC debe quedar limitada a `repo:cuevas5406/softball-world-lineup:environment:PF06-LAB`; restringir las ramas permitidas del entorno a V5.9. Limitar las operaciones KMS a esa clave y las operaciones S3 al prefijo `swl/pf06-lab/`, sin permiso de borrado para el runner. Esta alternativa requiere que el custodio confirme recursos existentes o autorice su alta, que puede generar cargos.

El módulo candidato está probado con dobles. Su conexión a AWS, las políticas y la integración con la provisión del rol quedan por ejecutar tras escoger la custodia y aprobar la revisión del ejecutor. La alternativa anterior con un archivo RSA privado montado sigue vinculada al runner dedicado.

## Fixture sintético

El inventario de LAB encontró cero cuentas, equipos y peloteros con los marcadores exigidos por el piloto. Para evitar configurar usuarios en cada ejecución, preparar una sola vez dos cuentas sintéticas de Auth, dos equipos sintéticos y un pelotero sintético con roster en el primer equipo. Marcas: cuentas `pf06-synth-…@example.invalid`, equipos `PF06-SYNTH-…` y pelotero con primer nombre `PF06-SYNTH`. La primera cuenta gestiona solo el equipo de prueba. La segunda sirve para probar aislamiento. Evitar modificar equipos o usuarios existentes. Autorizar por separado cualquier inicialización necesaria de esos datos. Un operador puede automatizar el alta de las cuentas confirmadas con Auth Admin desde un proceso de bootstrap restringido a LAB y fuera del piloto rutinario. Mantener esa credencial administrativa fuera de los secretos ordinarios del workflow. Guardar el manifiesto del fixture de una sola vez en `SWL_PF06_SYNTHETIC_FIXTURE`. Tras un ensayo que deje evidencia documental, preparar un pelotero sintético nuevo con el mismo par de equipos y cuentas, conservando el historial anterior.

## Registro propuesto en main

Único destino: `.github/workflows/pf06-lab.yml`. Contenido exacto: [main-registration.yml](main-registration.yml). SHA-256: `b43853b2dd1b0a987d3b375dbd235bc88b651bef591c84d4653f23887014b7dd`.

El registro declara el mismo disparador manual y las mismas opciones para que GitHub ofrezca el selector de rama. En main contiene un único job con condición constantemente falsa, sin permisos, secretos ni checkout. El workflow efectivo se toma de la rama de V5.9 al seleccionarla y conserva las comprobaciones de repositorio, rama y entorno. Ninguna fusión, configuración de firma, archivo de producción o rama ajena forma parte de la propuesta.

> Autorizo agregar exclusivamente `.github/workflows/pf06-lab.yml` a `main` con el contenido exacto de `main-registration.yml` y SHA-256 `b43853b2dd1b0a987d3b375dbd235bc88b651bef591c84d4653f23887014b7dd`. La autorización cubre el registro manual inerte. No cubre cambios de producción, fusión de V5.9, ejecución del piloto ni revisión del runner que habilita LOGIN.

Creación y verificación de este registro quedan pendientes de autorización específica. No se ha ejecutado el preflight alojado, la custodia AWS ni el piloto LAB.
