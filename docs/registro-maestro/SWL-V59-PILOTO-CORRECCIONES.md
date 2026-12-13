# Correcciones del piloto V5.9 · Primer corte

Referencia del piloto: `f2534cc2201b56b34fd75b1cf1f5efb6e1bd0dfe`, Actions `47548561321`. Punto de partida de la rama: `b4bda316870d69781ccc718bdbcb637b9c2f1cf5`. Se trabajó en un árbol independiente para conservar cambios locales de la auditoría anterior.

El catálogo de LAB `wgeziptdoabyicufnrfk` registró 23 partidos, 559 jugadas, 2 equipos, 34 peloteros, 4 usuarios, 4 identidades Auth y 1 identidad deportiva. El inventario no informa valores de secuencias ni huellas por partido. Para actualizar esas huellas y valores se necesita una autorización que identifique la consulta de solo lectura. SWL-192233, SWL-044847 y SWL-723115 son referencias protegidas y quedan excluidas de fixtures, ediciones y limpieza.

## Diagnóstico y código del corte

| PF | Estado |
| --- | --- |
| 01 | Analytics registró cinco respuestas HTTP 400 de `swl_v56_register_player_positions` entre las 15:27:50 y 15:28:46 del 5 de diciembre, hora dominicana. En esas mismas cinco solicitudes, los registros de PostgreSQL correlacionados por hora contienen «La posición principal debe ser válida». Flutter ofrece DH y el validador del servidor lo rechaza. La regresión reproduce el rechazo y confirma DH/1B con el ajuste aislado. Flutter usa un recibo de reintento persistente por cuenta y equipo. La nueva RPC crea, guarda posiciones y ficha en una transacción. En aislamiento se verificaron rollback al fallar el fichaje, reintento sin duplicar y rechazo de datos distintos para la misma solicitud. Quedan por cotejar los contratos instalados exactos y validar persistencia en LAB y Android. |
| 03 | La Agenda del Mánager muestra primero los activos y separa próximos, pendientes, finalizados, resultados y cancelados. Quedan por completar Pizarra y la incorporación de rivales externos. |
| 04 | Mis alineaciones reutiliza el editor y las plantillas del equipo desde Mi Equipo. Puede consultar la última usada sin partido asociado y guardar una plantilla explícitamente, con permiso del servidor. Falta validar en dos dispositivos. |
| 05 | Roster oficial independiente desde Mi Equipo, con búsqueda local, ficha, retiro sujeto a permisos y actualización de posiciones desde la fuente vigente. |
| 09 | La APK del piloto tiene SDK mínimo 24, objetivo 36 y bibliotecas arm64-v8a, armeabi-v7a y x86_64. Tamaño 71.532.657 bytes, firma permanente y SHA-256 verificados en la entrega. Android 12 supera el mínimo. La conjetura de espacio insuficiente requiere liberar almacenamiento y revisar el mensaje de instalación; el peso de descarga no equivale al total de espacio requerido. |
| 10 | Historial visible, ajustes en la tuerca, contador rojo y cantidad nueva. El receptor ya comprueba recepción repetida por aviso; se quitó la supresión de alertas para la bandeja reutilizada. Verificación física de sonido pendiente. El despacho inmediato exige diseño y autorización independiente. |
| 11 | LAB registra cero acreditaciones deportivas y cero excepciones voluntarias. La proyección vigente depende de acreditaciones. Se adelantaron C, H y E en el marcador de Fanático para mantenerlos cerca de los equipos. Completar un procedimiento de acreditación por ficha con consentimiento y validar todo el recorrido. |
| 12/17 | El inicio de Fanático comparte un banner fijo entre destinos y permite cambiar de destino con gestos o barra inferior. La pizarra Fanático usa el mismo banner en Jugadas, Alineaciones y Estadísticas, que también admiten gesto. Faltan otros roles y las comprobaciones físicas. |
| 14 | La aclaración del PDF va en el pie de página y no puede originar una página exclusiva de nota. Falta reexportar SWL-723115 y revisar tablas y estadísticas. |
| 16 | Resultados visibles y filtros, consulta al escribir sin indicador. La propuesta segura corrige nombres numéricos y acentos conservando acreditación, privacidad y roster activo. El directorio seguirá filtrando una ficha no acreditada. |
| 20 | El borrador local no enviado puede descartarse tras una confirmación. La eliminación en servidor, la doble aprobación y el flujo de limpieza auditada quedan pendientes. |
| 21 | Flutter muestra el umbral de 30 minutos. La propuesta mantiene los permisos y requisitos previos de inicio, cambia el límite del disparador e invalida avisos pendientes al comenzar. El ensayo verifica 31 minutos, el límite de 30 e invalidación. |

## Propuestas separadas

Los archivos de instalación y reversión están en `propuestas_lab/60_pf_registro`, `61_pf_busqueda` y `62_pf_inicio`. Cada instalación es una transacción. Consultar `propuestas_lab/SHA256-PF-PRIMER-CORTE.txt`. Especificar el commit publicado, el archivo y la huella antes de autorizar cada ejecución.

Antes de una instalación cotejar cuerpos, propietario y ACL reales con las versiones archivadas, verificar restricciones de posición de `players`, registrar recuentos, huellas de los partidos protegidos y valores de secuencias. Abortar ante divergencia. Después verificar las mismas huellas y confirmar permisos con una consulta separada. Las propuestas sustituyen funciones concretas. PF-01 también crea una tabla privada de recibos con RLS y una RPC autenticada. Ninguna propuesta migra datos existentes. El recibo guarda identificadores internos y una huella del formulario, sin guardar otra copia de los campos. Las regresiones usan PostgreSQL 17.11 desechable y fixtures sintéticos. La reversión de 01 conserva las fichas DH ya creadas, aunque la lógica anterior vuelve a rechazar editarlas con DH. La reversión de 21 restaura el límite anterior y conserva los avisos que ya hayan sido invalidados. No ejecutar reversión sin autorización.

## Dependencias abiertas

- PF-02: la solicitud requiere cuenta verificada y confirmación privada por el mánager autorizado, con expiración, revocación, exclusión concurrente y auditoría. El SWL público identifica la ficha. Separar solicitud de autorización y verificar al solicitante por un canal independiente antes de vincular.
- PF-06 y PF-07: consentimiento específico y propósito de torneo, minimización, cifrado y custodia de claves en servidor, roles separados, caducidad y borrado auditados. No registrar el valor original en auditoría. La exportación ordinaria es deportiva; la inclusión de documento requiere autorización por exportación y aviso de que WhatsApp conservará una copia fuera de SWL. La política y la base jurídica necesitan revisión antes de recoger documentos.
- PF-07, PF-08, PF-18 y PF-20: agenda por estados, PDF/Excel del roster, estadios, encuentros externos y eliminación controlada. Reusar contratos de equipo y alineación. La inclusión de un equipo o la eliminación de un confirmado requiere transacciones de doble autorización, preservación de estadísticas y auditoría.
- PF-11 a PF-15 y PF-17: proyección pública con acreditación de adultos y protección de menores, publicidad persistente, diamante, tablas de Box Score y acumulados y navegación por deslizamiento. Preservar créditos atómicos, Deshacer y el logo. La acreditación no se deriva del código SWL ni de la presencia de una cuenta.
- PF-10 y PF-19: despacho inmediato con el cron de respaldo y el remitente v10 existentes, y portal web con autorización de servidor, MFA y permisos separados. Preparar pruebas de consumo, deduplicación, caducidad y rollback. Mantener las funciones administrativas existentes hasta tener un portal probado.
- Físicas aplazadas: aislamiento al cambiar cuenta, recuperación de contraseña, vinculación, caducidad adicional, reprogramación y adelantos, portal, plantillas independientes, exportación del roster y estadios. Repetir PF-01, PF-05, PF-10, PF-14, PF-16 y PF-21 con un nuevo corte consolidado cuando se autorice.

## Evidencia del primer corte

- [Flutter y Analyze](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47645406019), código Flutter en `34677c6`: 302 pruebas aprobadas, prueba independiente de la bandera defensiva, 88 contratos Python y Analyze con 60 avisos informativos. Se construyó el bundle interno sin firma y se comprobó el logo. El paso de APK se omitió.
- [Auditoría PostgreSQL](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47644822972): siete trabajos aprobados. Se repitieron localmente con PostgreSQL 17.11 el registro atómico con dos conexiones independientes, los términos numéricos, abreviados y con acentos de Fanático, y el umbral e invalidación de avisos de inicio. El ensayo de motor y la simulación HTTP FCM se ejecutaron de forma aislada.
- El receptor y la actividad de Android compilaron aisladamente con Kotlin y API 36. La simulación de FCM no prueba sonido real. Los cambios de búsqueda y navegación se probaron en widgets. El PDF sintético conserva dos páginas para el juego completo y una para el equipo.
- El inventario posterior repitió los recuentos iniciales de partidos, jugadas, peloteros, equipos, 28 alineaciones, 11 retos, identidades y una plantilla. El catálogo Edge mostró únicamente `swl-fcm-dispatch` v10. Las tres referencias permanecieron fuera de todas las escrituras y fixtures.

## Seguimiento del piloto físico de la APK 5.9.0, código 6

APK evaluada: `8453a1da064f72dead6f443bc83e4fea9529c163`. Base de programación verificada: `41d0bfd246e2ac35ec21e6815d24b31f36a48942`. El commit que incorpora esta sección identifica el corte de programación.

| Incidencia física / matriz original | Evidencia, cambio y estado |
| --- | --- |
| 01 · Carrusel / PF-12 | Pendiente reproducir con campañas disponibles y cotejar con la presentación original. |
| 02 · Roster / PF-05, PF-07 | La propuesta 83 ya incluye la RPC del roster oficial. Pendiente reproducir la pantalla vacía con el equipo del piloto y validar exportación. |
| 03–07 | El supervisor identificó los cinco temas. La descripción literal completa requiere corroboración. La matriz de 21 requisitos PF usa una numeración independiente. |
| 08 · Directorio / PF-11, PF-16 | Flutter ya pide la primera página de peloteros al entrar y permite cargar las siguientes. La propuesta 86 habilita la consulta vacía explícita sin cambiar la elegibilidad. Requiere autorización SQL y validación física. Archivos: `lib/swl_role_screens.dart`, `propuestas_lab/86_pf11_directorio/`. |
| 10 · Diamante, historial y fichas / PF-11, PF-13 | El historial de pizarra oculta la jugada referenciada por una reversión y el marcador de reversión. Se conserva la lectura de eventos brutos para Deshacer. Pendientes la secuencia natural común, textos por rol y accesos a fichas. Archivos: `lib/swl_history_events.dart`, `lib/swl_advanced_scoreboard.dart`, `test/swl_history_events_test.dart`. |
| 13 · Deshacer tercer out / PF-13 | La función archivada de la propuesta 55 exige misma media entrada y de uno a dos outs para un out simple. El cambio automático de media entrada invalida esas condiciones. Pendiente propuesta integral que restaure estado previo y autorización concurrente. |
| 14 · Box Score Fanático / PF-14 | Pendiente conciliar la proyección defensiva con la vista Mánager. |
| 15 · Créditos / PF-13, PF-15 | Pendiente reproducir las jugadas con créditos faltantes y verificar su reversión. |
| 16 · Acumulados / PF-15 | Pendiente conciliar perfil, Box Score y resultados con cobertura confirmada. |
| 17 · Fotografías / PF-01, PF-08 | Pendiente sustituir los campos URL restantes y validar permisos de almacenamiento y fotos preexistentes. |
| 18 · Estadios / PF-03, PF-08, PF-19 | Agenda permite abrir el directorio y reutiliza el formulario de registro y el mapa actual. Pendientes uso inmediato, deduplicación geográfica y unificación auditada. Archivos: `lib/main.dart`, `lib/swl_stadium_directory.dart`. |
| 19 · Rival externo / PF-02, PF-18 | WhatsApp incorpora fecha, hora y estadio cuando están registrados. El formulario admite los formatos corto y existente. Pendiente emisión segura del código corto en el servidor. Archivo: `lib/main.dart`. |
| 20 · Documentos / PF-06, PF-07 | Flutter identifica almacenamiento criptográfico no habilitado en lugar del error genérico. La propuesta 81 sigue instalada y la clave definitiva requiere habilitación segura. Pendientes guardado, actualización y retiro con datos sintéticos en LAB. Archivo: `lib/swl_identity_document.dart`. |
| Backoffice / PF-19, PF-20 | Pasaron tres suites JavaScript de acceso, configuración y formularios. Pendientes validación con portal y operadores autorizados, y comprobaciones documentales en LAB. |

Pasaron los 90 contratos Python y el ensayo aislado de PostgreSQL 17.11 de 86 sobre las definiciones de 84 y 85. El ensayo comprueba páginas de 25 y 7 perfiles elegibles, exclusión de fichas ocultas o revocadas, ausencia de fotos privadas, sesión requerida, metadatos de permisos y reversión. Sin ejecución en LAB ni compilación de APK. La propuesta 66 sigue suspendida.

### Propuesta 86 · directorio del Fanático

Proyecto previsto `wgeziptdoabyicufnrfk`. Dependencias 84 → 85. La instalación y reversión son transaccionales, conservan el OID y los metadatos de la RPC y no escriben datos de aplicación ni secuencias. Si la definición esperada no coincide, la transacción aborta. La reversión se presenta para autorización independiente.

| Archivo en `propuestas_lab/86_pf11_directorio/` | SHA-256 |
| --- | --- |
| `instalacion.sql` | `bdbceb7a6eb52d5da69ce5821a6e3321d18c81f0f320d8eb1ce85844faad4226` |
| `reversion.sql` | `5e026894728316bb940dc3b3de39f67d6aa02ab73fd0bf719543ba2981f86d10` |

### Carrusel, roster y captura defensiva

| Incidencia | Cambio del corte y verificación pendiente |
| --- | --- |
| 01 · PF-12 | Se recuperó la presentación original de Inicio desde el historial Git, incluida la rotación de 3,5 segundos. Las campañas generales vigentes usan el mismo carrusel y la publicidad fija conserva su ruta. Pendiente campaña y enlaces en un dispositivo. `lib/main.dart`. |
| 02 · PF-05, PF-07 | La lista oficial usaba la RPC de 83 y la exportación consultaba por separado las tablas de fichajes y peloteros bajo RLS. Ambas comparten ahora la lectura oficial autorizada, con compatibilidad para la RPC anterior cuando la nueva no existe. Prueba dirigida de UUID, código, posición secundaria y refuerzo. Pendiente reproducir y exportar el equipo del piloto. `lib/main.dart`, `lib/swl_roster_repository.dart`, `test/swl_roster_repository_test.dart`. |
| 10 · PF-13 | La captura compartida permite seguir la pelota hasta el último defensor para un out. En una doble matanza encadenada se marca el primer retiro antes de continuar el tiro, con opción de atribución manual para outs separados. Se conserva el registro parcial. Pruebas dirigidas de outs directos y vías 6-3, 2-3, 2-4 y 7-2. Pendientes la notación persistida y el flujo unificado de error con asistencias. `lib/swl_fielding_capture.dart`, `test/swl_fielding_capture_test.dart`. |

La 86 conserva el orden y las huellas del corte anterior. Este corte no incorpora SQL para Deshacer el tercer out ni cambia el contrato de créditos instalado.

### Créditos, Box Score del Fanático y fichas contrarias

- 10 · PF-13. El formulario de error captura error, asistencias y outs en un mismo diamante. Un cambio en los destinos obliga a volver a validar los créditos. El historial del Fanático muestra la vía registrada y el del Mánager conserva el detalle por defensor. Archivos: `lib/swl_fielding_capture.dart`, `lib/swl_advanced_scoreboard.dart`, `lib/swl_history_events.dart`.
- 14–16 · PF-13 a PF-15. El Box Score del Fanático usa la RPC pública V5.9 con créditos y deja de sustituirlos por una lectura privada. Reutiliza el mismo cálculo de Box Score del Mánager y conserva la advertencia de cobertura parcial. Pendientes conciliación con acumulados en LAB y créditos históricos faltantes. Archivo: `lib/swl_game_detail_page.dart`.
- PF-11. Las fichas contrarias consultadas desde la pizarra usan la proyección pública y revalidan la publicación. Los peloteros del equipo propio que constan en la alineación conservan la ruta del mánager. Pendiente validación física.
- 13 · PF-13. Deshacer el tercer out sigue pendiente de restauración transaccional de la media entrada, corredores, turnos y créditos.

| Propuesta | Dependencias | Instalación SHA-256 | Reversión SHA-256 |
| --- | --- | --- | --- |
| 86 · directorio | 84 → 85 | bdbceb7a6eb52d5da69ce5821a6e3321d18c81f0f320d8eb1ce85844faad4226 | 5e026894728316bb940dc3b3de39f67d6aa02ab73fd0bf719543ba2981f86d10 |
| 87 · notación defensiva | 57, 80 y 84 en LAB; independiente de 86 | 48180ca19fa1a0efd1e1651d8609c29c888465ef8efd444b3335c6b7fc021682 | da901e4b44e4c55128a673d3fcb8daf3b5e25d46f3479f00f5a8be3fe58bce08 |

La propuesta 87 prepara persistencia para nuevas jugadas con vía capturada, proyección pública y reversión de funciones. Los registros históricos sin vía siguen sin notación. La reversión conserva las vías ya guardadas y deja de publicarlas. Requiere ensayo PostgreSQL aislado antes de solicitar autorización para LAB.

### Tercer out y notación · ensayo aislado

- **87** pasó en PostgreSQL 17.11 desechable con 57, 67, 76, 79, 80 y 84. Se verificaron las dos proyecciones públicas, el rechazo de una vía inválida sin avance de versión y la reversión exacta de los cuerpos y ACL.
- **88** guarda el estado previo al OUT sencillo con dos outs. Solo permite al mánager que anotó la jugada revertirla en la versión vigente. El ensayo ejecutó la función de entrada V5.6 archivada con un motor inferior sintético y comprobó media entrada, bases, corredor identificado, orden, autorización, evento de auditoría y exclusión del crédito revertido. La tabla de instantáneas queda privada y su contenido se conserva al revertir la propuesta. Los outs históricos sin instantánea y las demás variantes de tercer out quedan fuera de esta candidata.
- La regresión Flutter de seis entradas amplía sustituciones, relevos y doble play con un tercer out revertido. Verifica que el crédito omitido por la reversión no altere el cálculo de Box Score ni las tasas acumuladas.

| Propuesta | Dependencias y orden | SHA-256 instalación | SHA-256 reversión |
| --- | --- | --- | --- |
| 86 · Directorio | 84 → 85 → 86 | bdbceb7a6eb52d5da69ce5821a6e3321d18c81f0f320d8eb1ce85844faad4226 | 5e026894728316bb940dc3b3de39f67d6aa02ab73fd0bf719543ba2981f86d10 |
| 87 · Notación | 57, 80, 84 → 87 | 48180ca19fa1a0efd1e1651d8609c29c888465ef8efd444b3335c6b7fc021682 | da901e4b44e4c55128a673d3fcb8daf3b5e25d46f3479f00f5a8be3fe58bce08 |
| 88 · Deshacer OUT sencillo | 55 y contrato de motor verificado por 83 → 88 | 101e2fb8790089b38c6eba646d22f39b4b26dc6d102befad8f2a288fea7edcef | 48a61d78c3f01a66ff6f393155dad20fd9ba2598b1f1cbba5dafe19565dceca7 |

Se pueden ensayar conjuntamente 87 y 88. Cada instalación y reversión es independiente, requiere autorización para LAB y aborta si sus dependencias difieren. Ensayo reproducible en `propuestas_lab/87_pf13_notacion/ensayo.py`. El Backoffice y las demás incidencias fuera de defensa mantienen su estado previo.

### Bloque consolidado · variantes, estadio, fotografía, rival externo y documentos

- **89** amplía Deshacer el tercer out a out de corredor, sacrificio, hit con corredor retirado, error y ponche. Captura antes de mutar y restaura contadores colectivos, corredores, turno y crédito. El doble play conserva la ruta de 55. Ensayo aislado con cuerpos archivados y eventos terminales sintéticos, incluidos cierre con dos outs añadidos y reversión en orden 89 → 88.
- **Créditos del piloto**. Consulta agregada de solo lectura sobre SWL-723115, SWL-192233 y SWL-044847, excluyendo jugadas revertidas. Faltaban PO en un doble play (2), un out sencillo (1) y un ponche (1), y un error carecía de atribución individual. El hit con out observado tenía su PO. El disparador de receptor está habilitado. No se atribuyeron créditos históricos sin evidencia.
- **90** emite seis dígitos con caducidad de 24 horas, reserva única, límite persistente por cuenta y equipo, y aprobación del anfitrión. Conserva códigos largos y solicitudes anteriores. Ensayo aislado de emisión, compatibilidad, limitación y reversión.
- **91** habilita el uso inmediato en retos del equipo que registró el estadio, deduplicación y unificación auditada con MFA desde Backoffice. La publicación de fotos sigue sujeta a aprobación. Ensayo aislado de deduplicación, uso, rechazo sin MFA, auditoría, referencias preservadas y reversión.
- **92** retira la entrada manual de URL. La ficha vinculada usa la galería con reemplazo condicionado a la foto vigente y retirada de la anterior mediante Storage. Las rutas retiradas quedan bloqueadas contra revinculación. Ensayo aislado de propiedad, eliminación de foto activa denegada y reversión. El ensayo usa tablas sintéticas de Storage y no sustituye la comprobación de objetos reales en LAB.
- **81 · Documentos**. Confirmada la causa del fallo de guardado: las RPC están presentes y falta la clave de custodia en LAB. Se preparó el asistente de habilitación. Custodia, carga y prueba de guardado real siguen pendientes de autorización y ejecución por el responsable.

[Dependencias, huellas, reversiones y habilitación documental](SWL-V59-SOLICITUDES-SQL.md).


### Supervisión antes de autorizar 86–92

Las revisiones de 91 y 92 sustituyen sus artefactos del corte `66b58a4`. La 91 lista estadios pendientes para cualquier cuenta autenticada y permite seleccionarlos en retos a cualquier mánager con permiso sobre su propio equipo. Conserva revisión y privacidad de fotografías. La 92 desvincula el objeto anterior al cambiar de foto y conserva ambos objetos. Se retiraron la llamada de borrado del cliente y la propuesta de permiso DELETE. Quedan preparados los casos dirigidos de dos equipos y preservación de ambos objetos; todavía no se han ejecutado estas revisiones SQL. Los ensayos anteriores corresponden a las versiones previas de 91 y 92.

| Incidencia | Implementación y evidencia | Instalación o validación pendiente |
| --- | --- | --- |
| 01 | Carrusel restaurado en Flutter con su rotación original. Regresión general del corte aceptado. | Validación física con campañas vigentes. |
| 02 | Roster y exportación comparten la lectura autorizada. Prueba dirigida de UUID, código, posición secundaria y refuerzo. | Reproducir el equipo afectado y exportar en dispositivo. |
| 03 | Visibilidad deportiva. Política y filtros del Fanático; ensayos 82 y 84 de alta, privacidad y revocación. | Corroborar descripción literal del piloto y validar en dispositivo. |
| 04 | Búsqueda de equipos. Directorio inicial paginado y RPC de búsqueda al escribir; pendiente cotejo físico con cuenta independiente. | Corroborar descripción literal del piloto y validar en dispositivo. |
| 05 | Campañas publicitarias. Ensayo 93 y vista previa del portal; comprobar anuncio en dispositivo. | Corroborar descripción literal del piloto y validar en dispositivo. |
| 06 | Nombres e historial del Fanático. Ensayo 84 de nombres autorizados, reserva y revocación; regresión Flutter del historial. | Corroborar descripción literal del piloto y validar en dispositivo. |
| 07 | Orden C/H/E del marcador. Columnas después de las entradas. Regresión Flutter con aserciones en orden C, H, E. | Corroborar descripción literal del piloto y validar en dispositivo. |
| 08 | Directorio carga peloteros y equipos al abrir. Paginación y privacidad ensayadas. | 86 y validación física. |
| 09 | Registro contemporáneo del 12 de diciembre, 12:46:33 UTC: anotación tradicional supera 12 s y falla intermitentemente en SWL-879360; la sincronización responde. La propuesta 83 reduce consultas previas y está instalada en LAB. | Medir confirmación en dispositivo. El ensayo interno no acredita el objetivo inferior a un segundo. |
| 10 | Diamante, detalle de Mánager, historial de Fanático y fichas públicas contrarias implementados. Notación ensayada. | 87 y validación física. |
| 11 | Jugadas anuladas. El mandato describe ocultar la jugada revertida y su marcador de reversión. Implementado en el historial; hay regresión de ambos eventos con `reverts_version`. | Cotejar la numeración original y reproducir Deshacer en Mánager y Fanático. |
| 12 | Ficha deportiva del rival. El mandato describe acceso desde corredores, alineaciones e historial sujeto a elegibilidad. Se conserva la lógica del corte ya aceptado. | Cotejar la numeración original y comprobar perfiles visibles y reservados en ambos roles. |
| 13 | Tercer out simple y cinco variantes ensayados. Doble play conserva reversión 55. | 88 → 89 y validación física. |
| 14 | Box Score público consume la proyección defensiva V5.9. Regresión del Fanático aprobada. | Validación física con cobertura completa e incompleta. |
| 15 | Captura conjunta de outs, asistencias y error ensayada; ponche con receptor activo cubierto por 67. | Validar jugadas nuevas en dispositivos. Histórico sin evidencia queda sin atribución. |
| 16 | Box Score y acumulados reconciliados en seis entradas sintéticas, con sustitución, relevo y reversión. | Conciliación física tras instalación. |
| 17 | Formularios deportivos de pelotero, estadio y logo de equipo revisados. Sin campo manual para fotografía. | 92 revisada y prueba física con fotos preexistentes preservadas. La URL de campañas publicitarias conserva su función administrativa. |
| 18 | Directorio compartido y selección entre equipos preparados en 91 revisada. Unificación auditada ensayada en la versión anterior. | 91 revisada y validación con dos equipos, un revisor y foto pendiente. |
| 19 | Código corto, límite, caducidad y retrocompatibilidad ensayados. | 90 y validación física. |
| 20 | RPC de 81 instalada. Causa confirmada: clave de custodia ausente. Asistente preparado. | Autorización documental separada y prueba sintética de guardado y recuperación. |

Los créditos nuevos requieren captura válida. El motor rechaza atribuciones incompatibles y marca la cobertura insuficiente. El ponche acredita al receptor activo cuando se identifica; el sistema conserva la posibilidad de anotar una jugada sin imputar créditos dudosos. El partido sintético concilió 18 PO, 2 A y 1 E para el local y 18 PO para el visitante. El crédito revertido quedó excluido y las tasas quedaron indeterminadas cuando faltaba cobertura.

## Instalación renovada 88–92 en LAB

Archivos del commit `ef45e5a015851860de57a13d525b2f5e48fd8d2a`, cotejados por SHA-256. Proyecto `wgeziptdoabyicufnrfk`, PostgreSQL 17.11. Se confirmaron los COMMIT mediante consultas independientes. El control previo al COMMIT y la lectura posterior coincidieron con la línea base de 77 tablas, seis secuencias, tres partidos protegidos y las políticas de Storage.

| Propuesta | Confirmación independiente (UTC) |
| --- | --- |
| 88 | 2026-12-13 01:18:12.540717+00 |
| 89 | 2026-12-13 01:18:13.897221+00 |
| 90 | 2026-12-13 01:18:15.028078+00 |
| 91 | 2026-12-13 01:18:15.921419+00 |
| 92 | 2026-12-13 01:22:39.591102+00 |

Se comprobaron firmas y permisos de las RPC de Flutter para Deshacer, rival externo, estadios y fotos. Pendiente validación funcional en dispositivos. Las propuestas 86 y 87 permanecen instaladas. La clave documental, las purgas, los operadores y la APK quedan fuera de este corte.

### Publicidad adaptable y carrusel editorial

Evidencia física aportada por el arquitecto: acceso Backoffice desde PC y celular, TOTP mediante clave manual, aprobación del estadio Play La Altagracia, creación de Cuevas Burger - Combo KLK y visualización en la APK existente. La evidencia corresponde al corte anterior.

Flutter usa ancho disponible menos 16 dp y altura entre 60 y 84 dp para campañas propias, con imagen contenida. AdMob conserva el formato de 320 × 50. El carrusel de Inicio conserva las tarjetas originales y el intervalo de rotación, y consulta por separado las publicaciones administradas. Backoffice incorpora Carrusel, subida directa de imágenes, borradores, horarios, orden, categorías, enlaces y revisión previa en celular, tablet y horizontal.

Pasaron las pruebas dirigidas JavaScript de geometría, enlace WhatsApp y contrato del formulario y acceso. La propuesta 93 se preparó sin ejecutar SQL. Quedan pendientes su ensayo PostgreSQL, la comprobación real de subida con MFA y la validación física del nuevo diseño en Flutter. No se desplegó Backoffice ni se generó APK.

[Propuesta 93, dependencias, huellas y reversión](../../propuestas_lab/93_publicidad_editorial/README.md).
