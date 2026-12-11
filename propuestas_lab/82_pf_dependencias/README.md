# Propuesta 82 · Dependencias funcionales de V5.9

Candidata exclusiva para LAB `wgeziptdoabyicufnrfk`, rama `pruebas-de-V5.9`. Ejecutar únicamente el archivo de instalación de esta propuesta si se autoriza su commit y SHA-256. La 66 y sus piezas originales siguen suspendidas.

## Causa y cotejo actual

La prevalidación de la 66 detectó que la fixture usaba el creador del equipo como propietario. LAB usa el propietario designado de `swl_private.v58_owner` mediante el emisor privado `v58_check_link_issuer`. Se archivó el contrato correcto y se comprobó en aislado. Los intentos de instalación posteriores desconectaron o devolvieron `declined` y `expired`. El Registro Maestro carece de un COMMIT confirmado. Esta candidata no atribuye esos resultados a una causa SQL que el conector no devolvió.

La lectura actual del catálogo con el conector confirmó las dependencias de tablas de propietarios, roster, jugadores, retos, avisos, defensa, estadios, retiro y documentos. Ausentes los tres objetos privados de registro, solicitudes y publicación. Los cuerpos actuales requieren el cotejo exacto previsto dentro de la nueva transacción, que debe abortar ante cualquier discrepancia. El cotejo histórico de las siete definiciones que se reemplazarían y el contrato archivado de vinculación son la línea base de los controles exactos incluidos, no una nueva lectura remota de esos cuerpos.

## Cambios y preservación

1. PF-01. Registro y fichaje idempotentes con nombre y apellido, DH y posiciones secundarias.
2. PF-02. Solicitud por código y verificación independiente mediante el propietario designado y el contrato de LAB.
3. PF-11. Publicación autorizada desde roster y en el alta. Conservación del retiro y la privacidad.
4. PF-16. Búsqueda por código y nombre con las mismas reglas de visibilidad.
5. PF-21. Límite de 30 minutos. Reclamación concurrente de recordatorios y exclusión al iniciar. El aviso de inicio sigue utilizando el emisor existente. El disparador 77 procesa la inserción y el cron actual queda fuera del cambio.

La transacción exige PostgreSQL 17.11, valida las siete huellas previas, las dependencias de PF-02, la admisión de DH por los CHECK aplicables y los permisos. Antes del COMMIT compara las filas de las tablas preexistentes de `public`, `swl_private` y cuatro tablas Auth, sus secuencias, las definiciones ajenas y los triggers. Coteja los ACL de las funciones reemplazadas y las definiciones finales. El cambio no toma bloqueos preventivos sobre todo el motor. Si el cotejo detecta actividad concurrente o un contrato distinto, la operación debe abortar. Ejecutar en ventana de baja actividad y detenerse ante rechazo o retorno incierto del conector.

La reversión es independiente y necesita autorización propia. Restaura los cuerpos anteriores y retira las cuatro RPC agregadas. Conserva jugadores, fichajes, vínculos, solicitudes pendientes, recibos, auditoría, decisiones de publicación, avisos y secuencias. Una nueva instalación después de revertir requeriría una reactivación compatible con las tablas conservadas. La reversión no reactiva avisos invalidados.

## Ensayo PostgreSQL 17.11

Ejecutar `python propuestas_lab/82_pf_dependencias/ensayo.py PUERTO` solo en una instancia desechable por loopback con base vacía `swl_players_isolated`. Requiere psycopg. Se ensayan permisos por rol, propietario designado distinto del creador, rechazo de emisor divergente y de restricción incompatible con DH, concurrencia de fichaje, vinculación e inicio/tick, búsqueda por Fanático independiente, inicio a 30/31 minutos, rollback por pérdida inyectada y reversión con solicitudes pendientes. La fixture aplica el SQL de 69, 71, 72, 73, 74, 75, 77, 78 y 81. El transporte de 77, la dependencia de defensa y partes del motor anterior están representados mediante dobles. No se enviaron notificaciones. La prueba verifica que 82 mantiene las definiciones y triggers de esas propuestas y que el aviso de inicio encola una sola activación de 77. Queda la verificación integrada en LAB tras una instalación autorizada.

Confirmar la huella del [manifiesto](SHA256.txt) antes de una ejecución. Verificar COMMIT desde una sesión independiente y preservar, entre otros, SWL-192233, SWL-044847 y SWL-723115, datos Auth, vínculos y secuencias.
