# Roles y sucesión V5.8

La selección de experiencia conserva la sesión. Los permisos se calculan por equipo con los nombramientos vigentes, de forma independiente de la ficha deportiva. El menú Administración de equipos está disponible también para quien recibe un nombramiento desde Fanático o Pelotero.

El titular inicial se resuelve entre los administradores activos, priorizando al creador y después al administrador activo más antiguo. La tabla privada de titularidad registra las sucesiones nuevas sin cambiar la autoría histórica del equipo. El titular saliente conserva el puesto hasta que la cuenta destinataria acepta. Los cambios se restringen a un equipo y no escriben en cuentas, perfiles deportivos, favoritos ni encuentros existentes. La caducidad temporal se aplica al consultar el permiso y su fecha queda en el nombramiento y su auditoría.

Aplicar primero la migración de códigos del directorio 49 para que Flutter pueda canjear por código. El directorio 50 reutiliza los nombramientos permanentes existentes, centraliza las operaciones públicas de administración y protege las actualizaciones de partidos contra permisos revocados o caducados del mánager registrado. Los partidos cerrados y el historial deportivo se conservan. El relevo de un encuentro abierto actualiza únicamente su asignación administrativa.

El archivo de pruebas está destinado a un PostgreSQL aislado y revierte sus datos. La migración de instalación abre una transacción propia. LAB requiere autorización expresa.

## Instalación conjunta

Ejecutar únicamente `SWL-Roles-y-Codigos-transaccion-LAB.sql` previa autorización. El archivo instala primero las RPC de código y luego las de roles. Las dos migraciones independientes quedan como fuentes de referencia. El archivo conjunto necesita la base de invitaciones V5.8 instalada y usa el motor deportivo existente.

Las pruebas se ejecutan antes del COMMIT y se revierten mediante SAVEPOINT. Para evitar consumir números SWL o IDs de auditoría, se reinician transaccionalmente las secuencias solo dentro del SAVEPOINT. Antes del COMMIT se comparan los registros protegidos y el estado de cada secuencia. Cualquier fallo aborta toda la instalación.

En operación, la transferencia aceptada, la revocación y la renuncia reasignan los encuentros abiertos de la persona saliente. El relevo conserva marcador, versión, eventos y estadísticas. Las decisiones deportivas pendientes y los conflictos de representación pueden impedir el relevo. En ese caso no se retira el nombramiento. Si vence un nombramiento temporal, el servidor rechaza al temporal y el titular puede pulsar Recuperar encuentros de mánagers vencidos para asumir la asignación. La revocación es inmediata y la recuperación requiere esa acción.

La integración aislada ejecuta la RPC deportiva de bola con el nuevo mánager y rechaza al anterior. Flutter actualiza la autorización cuando Realtime informa un cambio de mánagers incluso con la misma versión deportiva. La entrega efectiva de Realtime en dos dispositivos está pendiente de prueba en LAB.
