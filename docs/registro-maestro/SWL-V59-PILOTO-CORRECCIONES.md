# Correcciones del piloto V5.9 · Primer corte

Referencia del piloto: `f2534cc2201b56b34fd75b1cf1f5efb6e1bd0dfe`, Actions `47548561321`. Punto de partida de la rama: `b4bda316870d69781ccc718bdbcb637b9c2f1cf5`. Se trabajó en un árbol independiente para conservar cambios locales de la auditoría anterior.

El catálogo de LAB `wgeziptdoabyicufnrfk` registró 23 partidos, 559 jugadas, 2 equipos, 34 peloteros, 4 usuarios, 4 identidades Auth y 1 identidad deportiva. El inventario no informa valores de secuencias ni huellas por partido. Para actualizar esas huellas y valores se necesita una autorización que identifique la consulta de solo lectura. SWL-192233, SWL-044847 y SWL-723115 son referencias protegidas y quedan excluidas de fixtures, ediciones y limpieza.

## Diagnóstico y código del corte

| PF | Estado |
| --- | --- |
| 01 | Analytics registró cinco respuestas HTTP 400 de `swl_v56_register_player_positions` entre las 15:27:50 y 15:28:46 del 5 de diciembre, hora dominicana. El registro disponible no trae el cuerpo del error. Flutter ofrece DH, pero el validador PostgreSQL versionado lo rechaza. La regresión reproduce el rechazo y confirma DH/1B con el ajuste aislado. Flutter encamina DH sin secundaria por el mismo contrato y mejora los avisos de permisos y posición. El alta y el fichaje siguen siendo dos operaciones, con recuperación del fichaje existente. Quedan por verificar persistencia real, ausencia de duplicados si se pierde la respuesta del alta y el SQL instalado exacto. |
| 04 | Mis alineaciones reutiliza el editor y las plantillas del equipo desde Mi Equipo. Puede consultar la última usada sin partido asociado y guardar una plantilla explícitamente, con permiso del servidor. Falta validar en dos dispositivos. |
| 05 | Roster oficial independiente desde Mi Equipo, con búsqueda local, ficha, retiro sujeto a permisos y actualización de posiciones desde la fuente vigente. |
| 09 | La APK del piloto tiene SDK mínimo 24, objetivo 36 y bibliotecas arm64-v8a, armeabi-v7a y x86_64. Tamaño 71.532.657 bytes, firma permanente y SHA-256 verificados en la entrega. Android 12 supera el mínimo. La conjetura de espacio insuficiente requiere liberar almacenamiento y revisar el mensaje de instalación; el peso de descarga no equivale al total de espacio requerido. |
| 10 | Historial visible, ajustes en la tuerca, contador rojo y cantidad nueva. El receptor ya comprueba recepción repetida por aviso; se quitó la supresión de alertas para la bandeja reutilizada. Verificación física de sonido pendiente. El despacho inmediato exige diseño y autorización independiente. |
| 14 | La aclaración del PDF va en el pie de página y no puede originar una página exclusiva de nota. Falta reexportar SWL-723115 y revisar tablas y estadísticas. |
| 16 | Resultados visibles y filtros, consulta al escribir sin indicador. La propuesta segura corrige nombres numéricos y acentos conservando acreditación, privacidad y roster activo. El directorio seguirá filtrando una ficha no acreditada. |
| 21 | Flutter muestra el umbral de 30 minutos. La propuesta mantiene los permisos y requisitos previos de inicio, cambia el límite del disparador e invalida avisos pendientes al comenzar. El ensayo verifica 31 minutos, el límite de 30 e invalidación. |

## Propuestas separadas

Los archivos de instalación y reversión están en `propuestas_lab/60_pf_registro`, `61_pf_busqueda` y `62_pf_inicio`. Cada instalación es una transacción. Consultar `propuestas_lab/SHA256-PF-PRIMER-CORTE.txt`. Especificar el commit publicado, el archivo y la huella antes de autorizar cada ejecución.

Antes de una instalación cotejar cuerpos, propietario y ACL reales con las versiones archivadas, verificar restricciones de posición de `players`, registrar recuentos, huellas de los partidos protegidos y valores de secuencias. Abortar ante divergencia. Después verificar las mismas huellas y confirmar permisos con una consulta separada. Las propuestas sustituyen funciones concretas y no migran datos existentes. Las regresiones usan PostgreSQL 17.11 desechable y fixtures sintéticos. La reversión de 01 conserva las fichas DH ya creadas, aunque la lógica anterior vuelve a rechazar editarlas con DH. La reversión de 21 restaura el límite anterior y conserva los avisos que ya hayan sido invalidados. No ejecutar reversión sin autorización.

## Dependencias abiertas

- PF-02: la solicitud requiere cuenta verificada y confirmación privada por el mánager autorizado, con expiración, revocación, exclusión concurrente y auditoría. El SWL público identifica la ficha. Separar solicitud de autorización y verificar al solicitante por un canal independiente antes de vincular.
- PF-06 y PF-07: consentimiento específico y propósito de torneo, minimización, cifrado y custodia de claves en servidor, roles separados, caducidad y borrado auditados. No registrar el valor original en auditoría. La exportación ordinaria es deportiva; la inclusión de documento requiere autorización por exportación y aviso de que WhatsApp conservará una copia fuera de SWL. La política y la base jurídica necesitan revisión antes de recoger documentos.
- PF-03, PF-07, PF-08, PF-18 y PF-20: agenda por estados, PDF/Excel del roster, estadios, encuentros externos y eliminación controlada. Reusar contratos de equipo y alineación. La inclusión de un equipo o la eliminación de un confirmado requiere transacciones de doble autorización, preservación de estadísticas y auditoría.
- PF-11 a PF-15 y PF-17: proyección pública con acreditación de adultos y protección de menores, publicidad persistente, diamante, tablas de Box Score y acumulados y navegación por deslizamiento. Preservar créditos atómicos, Deshacer y el logo. La acreditación no se deriva del código SWL ni de la presencia de una cuenta.
- PF-10 y PF-19: despacho inmediato con el cron de respaldo y el remitente v10 existentes, y portal web con autorización de servidor, MFA y permisos separados. Preparar pruebas de consumo, deduplicación, caducidad y rollback. Mantener las funciones administrativas existentes hasta tener un portal probado.
- Físicas aplazadas: aislamiento al cambiar cuenta, recuperación de contraseña, vinculación, caducidad adicional, reprogramación y adelantos, portal, plantillas independientes, exportación del roster y estadios. Repetir PF-01, PF-05, PF-10, PF-14, PF-16 y PF-21 con un nuevo corte consolidado cuando se autorice.
