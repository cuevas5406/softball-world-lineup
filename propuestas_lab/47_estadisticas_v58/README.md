# V5.8 · Perfiles oficiales

El perfil vinculado reutiliza la identidad de V5.7. La invitación existente asocia el UUID deportivo a la cuenta autenticada, con una restricción única para ambas identidades. Cambiar la vista a Pelotero no revoca el rol de mánager.

La RPC propuesta añade una proyección de lectura autenticada. Filtra por partidos oficiales y pagina cinco partidos por lote por fecha e ID. La selección para el perfil personal se resuelve con el UUID vinculado en el servidor. El selector de equipos usa la representación registrada en cada partido, independientemente de la afiliación actual. El detalle de partidos reutiliza la proyección pública de Box Score y la consulta de evidencia CL de V5.7. Los cálculos pasan por el motor de Flutter de V5.7 y combinan conteos, no promedios por partido. Una discrepancia histórica no se convierte en cero. V5.8 usa como fecha del partido el campo oficial disponible `created_at`, igual que el perfil anterior. Los límites de los filtros usan la fecha local del dispositivo.

El roster se consulta con los permisos existentes. Por ahora la defensa individual muestra partidos con posición registrada, y la colectiva muestra errores del marcador. PO, asistencias y errores individuales requieren una fuente de anotación defensiva verificable. El filtro admite intervalos y equipo representado y la lectura está separada de la UI. Agregar torneo, copa y geografía requiere identificadores persistidos del partido.

Con la RPC aún sin instalar, el perfil de pelotero conserva el historial y las estadísticas disponibles en V5.7. El perfil de equipo puede mostrar resultados, historial oficial y roster según los permisos de la cuenta. El detalle acumulado nuevo queda pendiente de instalar y validar en LAB. No se requiere cambiar funciones o tablas previas ni los partidos existentes.

`SWL-Estadisticas-V58-LAB.sql` contiene la propuesta de instalación y comprobaciones de dependencias y permisos. `pruebas_integracion.sql` está preparado para una copia desechable del esquema y revierte el fixture. La propuesta y las pruebas SQL no se ejecutaron. La carga queda en lotes y cada Box Score se calcula una vez por partido consultado en la sesión del perfil.

## Validación transaccional

El archivo de instalación ahora incluye un único bloque de transacción. Protege la comparación con bloqueos de lectura, crea la función y sus permisos, ejecuta el fixture dentro de un SAVEPOINT, revierte el fixture y verifica recuentos y huellas de doce tablas deportivas antes del COMMIT. La vista y la tabla de comparación son temporales. No instala índices. LAB ya tiene el índice por estado y fecha. El crecimiento de la carga debe volver a medirse antes de decidir índices nuevos.

Los perfiles nuevos abren en el año actual. Los límites de periodo y el equipo se envían a PostgreSQL antes de construir el detalle. El historial general se pide al seleccionarlo y conserva la paginación. El equipo representado se verifica nuevamente en Flutter a partir del Box Score, por lo que un partido donde el equipo filtrado fue rival no atribuye estadísticas erróneas. La consulta mantiene una sola participación por partido e identidad. Una futura competencia puede restringir la selección de partidos por identificador dentro del mismo paginador y usar la misma deduplicación, sin insertar copias de estadísticas.

Se probó el archivo exacto en PostgreSQL aislado con las definiciones de LAB y la proyección CL de V5.7. Pasaron los permisos, seis oficiales en dos páginas, exclusión de registros FINAL y CANCELLED, filtros y validación de cursores. El COMMIT dejó instalada la RPC solo localmente y eliminó los fixtures. Un fallo forzado tras las pruebas revirtió también la instalación. El archivo no se ejecutó en LAB.
