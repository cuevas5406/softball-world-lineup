# Estado actual de Softball World Lineup


## SWL V5.9 LAB · Reparación consolidada de código 6

Entrega del 12 de diciembre de 2026, versión 5.9.0, código 6. El commit `8453a1da064f72dead6f443bc83e4fea9529c163` conserva el código del corte autorizado `8278dc6`. Solo se ajustó el workflow de entrega para el nuevo código, la APK base y los controles de versión y certificado. [GitHub Actions](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48985039156).

- [APK LAB](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48985039156/artifacts/16621736345), [ZIP de código fuente](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48985039156/artifacts/16620479891) y [evidencia Android](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48985039156/artifacts/16621935821). SHA-256 de APK `4e542bb65af552ecb11a828ff767d34f4c5369c36257380078d6e6e490bcea60`. Certificado permanente `266b0773d8d71ee0b711f9a37172538703efadb8debdad14cf3ef95151609c04`.
- 72.254.677 bytes. Frente a V5.8 LAB, +1.608.232 bytes (+2,276 %). Frente a V5.9 LAB código 5, −278.700 bytes (−0,384 %). Logo y comparación de recursos aprobados.
- 330 Flutter, prueba separada de configuración defensiva y 90 contratos Python aprobados. En emulador pasó el arranque limpio y el arranque tras actualizar desde código 5 con instalación sobre la existente y conservación de la fecha original de instalación.
- Corte con las correcciones del piloto documentadas en la matriz y destino Supabase LAB `wgeziptdoabyicufnrfk`. Las propuestas 83, 84 y 85 se verificaron en LAB en sus instalaciones autorizadas. Quedan pendientes la medición física de anotación, la revisión de las pantallas del piloto y la comprobación de sesiones reales y datos locales al actualizar en dispositivos. El emulador valida la conservación de la instalación, con arranque sin red.
- Sin SQL durante esta entrega, sin APK intermedias ni cambios en producción. La 66 sigue suspendida.



## SWL V5.9 LAB · APK consolidada de código 5

Entrega firmada del 11 de diciembre de 2026. El commit de compilación `f49055d16029e720200f6353240c280e14d5c8d1` tiene el mismo árbol que el corte autorizado `9c29fc444fddfc8455c082d06bc029c5b9f9a1e3`. Se activó la única ejecución de entrega mediante la marca prevista por el workflow. [GitHub Actions](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48711437517).

- [Descarga APK LAB](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48711437517/artifacts/16486762021), [ZIP de fuentes y evidencia](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48711437517/artifacts/16486297948) y [evidencia de arranque Android](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48711437517/artifacts/16486154980).
- Versión 5.9.0, código 5. APK SHA-256 `2f95a1d047a37d6cd85cd4067c0a8e3a5d11ca71a3f1d8aa9307a8ba85e70520`. Certificado permanente LAB SHA-256 `266b0773d8d71ee0b711f9a37172538703efadb8debdad14cf3ef95151609c04`.
- Tamaño 72.533.377 bytes frente a 70.646.445 de LAB V5.8, +1.886.932 bytes (+2,671 %). Frente a V5.9 código 4, +1.000.720 bytes (+1,399 %). El pipeline validó el logo oficial, comparó los recursos y comprobó el paquete Android.
- Pasaron 329 pruebas Flutter, la prueba independiente de bandera defensiva y 90 contratos Python. El emulador Android confirmó instalación limpia, arranque sin red y actualización desde la APK LAB de código 4 con conservación de la fecha de instalación.
- El binario apunta a Supabase LAB `wgeziptdoabyicufnrfk`. Los contratos de las propuestas instaladas, incluida 82, se cotejaron previamente. Quedan pendientes en dispositivos físicos la autenticación y los permisos por rol, Realtime entre dispositivos, funciones deportivas y notificaciones reales autorizadas. El Backoffice sigue pendiente de validación con operadores MFA y publicación autorizada.
- La estructura documental 81 está instalada. La clave definitiva, la prueba de recuperación bajo custodia y la purga permanecen pendientes por separado. Mantener excluidos documentos reales. La 66 sigue suspendida. Esta entrega no ejecutó SQL, no desplegó el Backoffice ni modificó producción.


Corte del 30 de noviembre de 2026, hora de República Dominicana. Repositorio `cuevas5406/softball-world-lineup`, rama `pruebas-de-V5.8`, base funcional [d4f1942](https://github.com/cuevas5406/softball-world-lineup/commit/d4f1942fd00b6c738802b6693300b5f4c8f36d69). LAB `wgeziptdoabyicufnrfk`. Véanse las [decisiones](SWL-REGLAS-Y-DECISIONES.md) y la [hoja de ruta](SWL-HOJA-DE-RUTA.md).

## Arquitectura y SWL Core Engine

| Capa | Responsabilidad | Referencias |
| --- | --- | --- |
| Flutter y Dart para Android | Sesión, navegación por experiencia, Agenda, equipos, roster, alineaciones, pizarra, Box Score y perfiles | [lib](../../lib) |
| PostgreSQL en Supabase | Datos persistentes, autorización por equipo, RPC transaccionales, historial, identidades y nombramientos | [Propuestas y pruebas SQL](../../propuestas_lab) |
| Supabase Auth y Realtime | Identidad de cuenta y avisos de cambios. Flutter vuelve a consultar el estado oficial para sincronizar dispositivos | [Lobby en vivo](../../lib/swl_live_lobby.dart) |
| GitHub Actions | Pruebas Flutter y contratos Python. Compilación Android por el propietario | [Workflows](../../.github/workflows) |

El SWL Core Engine es el conjunto de RPC deportivas y reglas Flutter que comparten la pizarra, el historial y el Box Score. El servidor valida permisos, versión, turno y estado del partido al aceptar jugadas. Una jugada puede actualizar marcador, bases, outs, turno, media entrada, estadísticas e historial como parte de la misma operación. Flutter prepara la interacción y presenta el estado oficial. Realtime dispara la lectura y un relevo de mánager requiere refrescar permisos incluso si la versión deportiva sigue igual. Las estadísticas acumuladas agregan conteos del Box Score oficial por partido e identidad, con soporte de períodos y representación histórica. [Reglas deportivas](../../lib/swl_play_rules.dart) · [Box Score oficial](../../lib/swl_official_box_score.dart) · [Estadísticas acumuladas](../../lib/swl_accumulated_stats.dart)

## Versiones y funcionalidades

| Versión | Estado y alcance |
| --- | --- |
| V5.2 a V5.5 | Iteraciones de anotación, corredores, historial, alineaciones y sincronización. Antecedentes del motor actual. |
| V5.6 | Pizarra única, permiso del equipo al bate, cambio de mitad automático, doble play y sacrificio, alineaciones con P/DH y posiciones secundarias, inicio de partido y cierres reglamentarios. |
| V5.7 | Cerrada. Agenda y retos, elegibilidad por UUID, sustituciones en vivo, cambio de pitcher, cancelación conjunta, modo Fanático, Box Score separado, DP ampliado y deshacer, e historial sincronizado. |
| V5.8 | Rama activa. Flutter incorpora perfiles deportivos, filtros, estadísticas acumuladas, vinculación por código y administración de roles. LAB tiene instalada la transacción conjunta de roles y códigos. La pérdida del pitcheo acumulado de SWL-0019 se corrigió en Flutter. Queda la validación física del perfil. |

Entre las correcciones probadas en etapas anteriores están la columna ambigua del error defensivo, el selector que abría en el turno 1, la RPC faltante de cambio de pitcher, las duplicidades entre alineaciones y la reconstrucción del Box Score para carreras, entradas de pitcheo y orden de lanzadores. Se corrigió la ruta de cierre automático y queda por reproducir el caso físico de súper knockout que falló en 3.ª baja con marcador 16–1.

## Registro de instalaciones y evidencia

| Bloque | Estado | Referencia |
| --- | --- | --- |
| Roles y códigos V5.8 | COMMIT confirmado en LAB. Instaladas `swl_v58_claim_player_code`, `swl_v58_register_my_player`, `swl_v58_team_roles`, `swl_v58_change_team_role` y `swl_private.team_owner`. RPC ejecutables por `authenticated` y denegadas a `anon`. | [SQL exacto en d4f1942](https://github.com/cuevas5406/softball-world-lineup/blob/d4f1942fd00b6c738802b6693300b5f4c8f36d69/propuestas_lab/50_roles_v58/SWL-Roles-y-Codigos-transaccion-LAB.sql). SHA-256 `37870566749b75c78f310fb3282eb41c5837bf6b53ea194ab2f51f48bf8d1b74`. |
| Intento original de roles y códigos | ROLLBACK confirmado por `42501` al intentar reiniciar una secuencia propiedad de Supabase Auth. Reemplazado por el commit anterior. | [SQL original en 3451974](https://github.com/cuevas5406/softball-world-lineup/blob/3451974efe1fd1dd67f598d7c8094533c793da39/propuestas_lab/50_roles_v58/SWL-Roles-y-Codigos-transaccion-LAB.sql). SHA-256 `bea5e84a07ea7fef4b20976e3eb89288ae769b0ee1e0ab983632e568df16da9a`. |
| Base de vinculación V5.8 | Presencia confirmada por las dependencias verificadas durante el COMMIT conjunto y por la identidad vinculada. Commit exacto y SHA-256 de la ejecución histórica por conciliar. | [Base de vinculación](../../propuestas_lab/48_vinculacion_v58) |
| RPC deportivas y administración V5.7 | Operación registrada en LAB para cambio de pitcher, cancelación conjunta, Box Score, DP y deshacer. La referencia de archivo instalado, commit y huella requiere evidencia por intervención. | [Historial SQL del repositorio](../../propuestas_lab) |
| Estadísticas V5.8 | La RPC de estadísticas está presente en LAB. La lectura de SWL-0019 confirmó el mismo Box Score en los siete juegos del perfil. El commit y SHA-256 de la ejecución histórica siguen por conciliar. | [Propuesta y pruebas de estadísticas](../../propuestas_lab/47_estadisticas_v58) |

El archivo conjunto pasó las pruebas de autorización y deporte y los controles de integridad de 29 tablas antes del COMMIT. Revirtió los fixtures con SAVEPOINT y restauró las secuencias de código de pelotero, auditoría de administración y eventos de juego. Las secuencias de Auth quedaron fuera del reinicio. Las huellas de los 18 partidos y del conjunto de identidades deportivas coincidieron antes y después. SWL-0019 sigue vinculado a la cuenta fundadora de Los Jodones.

## Pruebas y continuidad

- Flutter V5.8, último corte funcional reportado: 253 pruebas aprobadas y 40 hallazgos de `flutter analyze`. El conteo de análisis se registra por separado de las pruebas.
- Python: 79 contratos aprobados durante la corrección de roles y códigos.
- PostgreSQL aislado: reproducción del 42501 original, COMMIT corregido y ROLLBACK forzado. LAB: pruebas incluidas en el SQL autorizado y verificación posterior de RPC, permisos, titularidad e integridad.
- Pruebas físicas V5.7: teléfono de Los Jodones y tablet de Los 300 mostraron marcador, conteo, outs y cambio de mitad consistentes. Se confirmó que solo anota el mánager del equipo al bate. Hubo validación reportada del flujo Fanático y del cierre/estadísticas. La confirmación específica del archivo compartido por WhatsApp y los flujos nuevos de roles sigue por registrar.
- Pitcheo acumulado V5.8: el agregador conserva los créditos comprobados como mínimos cuando el historial es incompleto y omite los partidos donde el pelotero no lanzó. LAB se consultó solo en lectura. [Comparación de SWL-0019 por partido](SWL-EVIDENCIA-PITCHEO-0019.md).
- Módulo Pelotero V5.8: Inicio, Estadísticas, Agenda, Equipos y Perfil funcionan como vistas propias. Comparten la identidad vinculada y el historial oficial paginado. La tarjeta exporta un PNG con los datos del filtro seleccionado mediante el panel de compartir de Android. [Implementación y verificación](SWL-MODULO-PELOTERO.md).
- Refinamiento visual Pelotero: amarillo SWL, equipos y partidos en tarjetas, gráficos de métricas oficiales exactas y distribución adaptable. [Implementación y verificación](SWL-MODULO-PELOTERO.md#refinamiento-visual).
- Punto exacto de continuación: validar en teléfono y tablet el perfil vinculado, el historial de SWL-0019, los filtros, el acceso al Box Score y la tarjeta recibida en WhatsApp. Registrar la comprobación en la [hoja de ruta](SWL-HOJA-DE-RUTA.md).


## Consolidación V5.8 — 1 de diciembre de 2026

Cambios publicados en Flutter, pendientes de ejecución de CI y nueva APK:
- Persistencia del último rol por cuenta, incluidos mánager sin equipos y navegación explícita desde notificación: `35af082`.
- Tarjeta deportiva por especialidad, precarga de foto y logo, aviso ante fallo de imagen: `d8b04f8`, `f6672dc`, `d20a9bd`.
- Fanático: selección amarilla, mensajes de favoritos y encabezado según estado del partido: `885096a`, `86e0617`.
- Agenda: separar activos, futuros, sin fecha y vencidos: `55d397c`. Conciliación de datos reales de retos y partidos aún pendiente.
- Logros de bateo y ponches en perfil y tarjeta, con filtros y partidos oficiales: `337efec`, `f189f9d`, `9a89f25`, `e9f4df6`.
- Pruebas nuevas de logros y Agenda escritas, no ejecutadas de forma verificada: `432f472`, `55ab321`, `41d907c`.

Pruebas físicas previas reportadas: perfil SWL-0019, filtros, Box Score, equipos, biografía persistente, cambio a Fanático, favoritos persistentes y envío de tarjeta por WhatsApp. La tarjeta anterior no incluía correctamente foto y logo del equipo; repetir exportación con la nueva versión. La administración de roles fue inspeccionada visualmente; transferencia, revocación y expiración físicas quedan pendientes. Solo se dispone de dos cuentas/dispositivos de prueba.

No se ejecutó SQL ni se generó APK durante esta consolidación. Los conteos históricos de pruebas no certifican estos commits. Próximo paso: verificar CI, corregir fallos, compilar una sola APK por el usuario y repetir las pruebas físicas afectadas. No declarar V5.8 aprobada hasta obtener evidencia.

- Refinamiento de evidencia visual: rejilla compacta para bateo y pitcheo en móvil y comprobación del logo SWL antes de capturar la tarjeta en ambos tamaños. [Revisión de capturas](SWL-MODULO-PELOTERO.md#revisión-de-capturas).

## Correcciones funcionales y navegación V5.8

- Pelotero mantiene la navegación mientras presenta errores locales y normaliza identificadores vacíos del filtro de equipo. La causa exacta del gris en la APK anterior queda pendiente de confirmar con el registro de Android.
- Agenda aísla carga y reintento de En vivo, Confirmados y Resultados. El Registro Maestro vigente marca el SQL de agenda confirmada como pendiente de instalación. Flutter conserva el fallo explícito de esa fuente cuando no responde.
- Los módulos usan páginas deslizables en los hubs. La anotación, las alineaciones, el Box Score, los calendarios y los formularios de detalle conservan su propia ruta y sus gestos.
- La tarjeta puede exportarse con iniciales cuando falla la foto. El período, el equipo y la fecha del filtro se guardan localmente por cuenta. La edición de biografía sigue usando la ruta existente y se debe comprobar tras reiniciar Android.
- [Auditoría de CL de SWL-0019](SWL-AUDITORIA-CL-0019.md). El mínimo histórico de 19 es compatible con el mínimo reconstruido de 20. Los totales desconocidos conservan su indicador.
- Pendiente en Android: pulsar estadísticas de Los Jodones y salir sin reiniciar, probar los tres hubs por gesto, comprobar Agenda cuando falta su RPC, reiniciar tras editar «Sobre mí» y recibir en WhatsApp la tarjeta con y sin foto.

## Estabilización para pruebas generales de diciembre

- El propietario confirmó en Android la última corrección de V5.8. Esa confirmación corresponde al corte anterior y no sustituye la validación física del nuevo corte.
- Pelotero y Fanático comparten la lectura paginada de confirmados. Si falta la RPC, se indica que los próximos confirmados aún no están disponibles y se conservan En vivo, Resultados y el reintento. [Propuesta de Agenda y plan de verificación](SWL-ESTABILIZACION-V58.md).
- Los cambios de este corte usan el motor estadístico vigente. Se contrastaron crédito individual, pitcheo y posición acreditada con la fuente compartida por el Box Score en pruebas. Para SWL-0019, la comparación histórica mantiene sus límites de evidencia.

## Agenda LAB y publicidad de prueba

- Agenda: ejecutado únicamente el archivo autorizado de `e9e6e70`, huella `e55a6bb75a703d5bc00c729ec57637f59c66d8b10097f72404af095242418343`, en `wgeziptdoabyicufnrfk`. El lote confirmó COMMIT después de los controles integrados de permisos. Solo crea la RPC de lectura y sus permisos. Falta confirmar en Android un próximo aceptado con cada rol.
- Publicidad: un espacio debajo de Jugadas. Patrocinador elegible, AdMob de prueba en lectura oficial cuando se permite y promoción SWL de respaldo. [Operación y privacidad](SWL-PUBLICIDAD-V58.md).
- Revisión del análisis anterior: 41 indicaciones de deprecación y 9 avisos. Se simplificaron cuatro comprobaciones redundantes de nulidad en la pizarra de solo lectura. Las cuatro referencias de suscripciones push y el aviso de una variable de prueba quedan como mantenimiento independiente.

## Corrección de altura en la pizarra V5.8

- La ejecución oficial `46792892362` registró 265 pruebas aprobadas y un desbordamiento en «Desbloquea al aplicar la versión oficial con historial pendiente». Flutter 3.50.0 reportó 15 px disponibles y un exceso de 11 px en la columna de historial. Antes de publicidad el historial recibía todo el remanente. El banner competía con él y su condición se evaluaba antes de descontar su alto y los márgenes.
- El encabezado, el aviso de sincronización y el historial conservan su contenido. La pizarra deja un mínimo para este panel y permite desplazar el conjunto en pantallas cortas. El banner mantiene su posición debajo de Jugadas. El historial conserva su desplazamiento propio y el controlador de actualización.
- El diagnóstico de ancestro desactivado aparece en el inspector al preparar el informe del RenderFlex ya desmontado. El registro no muestra una llamada de SWL a un ancestro después del desmontaje.
- Se mantiene intacta la prueba original y se añade una regresión para móvil pequeño, móvil grande y tablet. Los workflows LAB y oficial verifican la rama V5.8 con Flutter 3.50.0 y Java 21.
- La reejecución oficial del commit anterior reprodujo el fallo con la misma huella de 15 px y 11 px de exceso. En la nueva matriz, el fallo de historial se simula con una respuesta sin reintentos de transporte, para comprobar el aviso de UI y el desplazamiento sin dejar temporizadores simulados activos al desmontar.
- El reloj de entrada dispone de un ancho flexible entre indicadores y diamante para pantallas estrechas. Los controles conservan sus dimensiones y el texto de entrada puede envolver.

## Incidente de arranque Android tras 1e4685d

- La captura física muestra el aviso de cierre repetido de Android. Las APK exactas Oficial y LAB del mismo commit reprodujeron el cierre en Android API 35. [Logcat de reproducción](https://github.com/cuevas5406/softball-world-lineup/actions/runs/46799511236).
- La excepción fatal nace en `androidx.startup.InitializationProvider` al ejecutar `WorkManagerInitializer`. La excepción interna indica que no puede instanciar `androidx.work.impl.WorkDatabase`. Esto ocurre antes de Flutter, Supabase y el consentimiento de anuncios.
- `main.dart` y la inicialización de notificaciones coincidían byte por byte con `e9e6e70`. La integración añadió el SDK publicitario y su configuración nativa. El identificador de aplicación AdMob sigue siendo el de muestra para ambas compilaciones.
- Las reglas R8 de release conservan la clase Room de WorkManager y su implementación generada que se resuelve por reflexión. Se mantiene la optimización del resto del APK. [Incidencia upstream](https://github.com/googleads/googleads-mobile-flutter/issues/1444).
- Flutter presenta el primer fotograma antes de restaurar Supabase. Firebase y registro FCM se inician desde el hub y quedan fuera de la bienvenida. Se conserva el espacio bajo Jugadas y el flujo de consentimiento de AdMob.
- Ambos workflows de V5.8 verifican la bienvenida real sin red en Android API 35, en instalación nueva y tras `adb install -r`. El emulador normaliza solo la firma de la APK anterior de prueba para poder ensayar la actualización con la misma identidad. Las APK entregadas conservan la firma generada por su compilación.
- La APK anterior contenía ambas clases DEX, pero `WorkDatabase_Impl` carecía de `<init>`. Los certificados de las dos APK anteriores eran distintos, así que para actualizar un dispositivo existente Android exige la clave de la APK que quedó instalada. La prueba con firma común comprueba la actualización sin borrado en el emulador y no acredita la compatibilidad entre certificados distintos.

## V5.9 en desarrollo

La rama `pruebas-de-V5.9` continúa desde `c8d205d`. [Auditoría, cambios y pendientes de V5.9](SWL-V59-AUDITORIA.md).

## V5.9 LAB — entrega firmada del 3 de diciembre de 2026

La ejecución [55 de GitHub Actions](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47165467380) del commit `c4647a575de6278b252941f602fd47ba4e76215d` terminó correctamente. Pasaron 278 pruebas Flutter y 88 contratos Python. Analyze informó 53 avisos informativos de deprecación. El workflow validó el almacén LAB, firmó la APK y comprobó su certificado SHA-256 contra la variable de GitHub. El logo se conservó y la comparación no encontró gráficos cambiados ni faltantes.

- [APK LAB 5.9.0 (versionCode 3)](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47165467380/artifacts/15757410380) y [ZIP de fuentes](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47165467380/artifacts/15754403597).
- La APK pasó de 70.646.445 bytes en V5.8 a 71.121.801 bytes en V5.9. El aumento es de 475.356 bytes (0,673 %).
- En Android 15, la bienvenida abrió sin red en instalación limpia y tras actualizar desde una copia de V5.8 firmada para el ensayo con el certificado LAB permanente. La APK original de V5.8 usa otro certificado. La actualización sobre una instalación existente depende del certificado instalado. [Comparación, capturas y Logcat](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47165467380/artifacts/15757060696).
- La instalación de la migración y la conservación de los datos históricos constan en [Validación del motor](SWL-V59-VALIDACION-MOTOR.md). Quedan pendientes las pruebas físicas en teléfono y tablet, incluidas sincronización, anotación, permisos por rol, cierre y exportaciones, antes de iniciar el [piloto con equipos reales](SWL-V59-PILOTO-EQUIPOS.md).

## V5.9 — corrección 01 del motor deportivo

- La compilación LAB definitiva incluye `SWL_V59_FIELDING_ENABLED=true`. Los cambios de rama ejecutan validación sin APK salvo petición manual o commit marcado `[apk-v59]`.
- Error defensivo muestra posición, nombre y dorsal de la defensa vigente en el formulario. El mánager selecciona responsable o confirma que solo se acredita al equipo. La evidencia para carreras limpias sigue contraída por defecto y los créditos se envían con la jugada por la RPC V5.9 existente.
- SWL-044847. Solicitar o rechazar la cancelación aumenta la versión del juego. La RPC vigente de Deshacer exige que la jugada y la pizarra estén en esa misma versión. Flutter conserva la identificación del doble play y muestra el motivo cuando el servidor ya no permite revertirlo. La reversión después de un rechazo requiere un ajuste transaccional autorizado en LAB. El cliente mantiene el control de versión y permisos del servidor.
- Box Score reconstruye el orden de titulares y sustitutos por turno a partir de la alineación y el historial, conserva las estadísticas por pelotero y usa la misma tabla en pantalla y exportaciones. El pitcheo mantiene su orden de participación.
- Alcance físico pendiente para la siguiente APK consolidada. Verificar sincronización, créditos y reversión en dos dispositivos, y contrastar turnos y totales con SWL-044847. Se conservaron SWL-044847 y SWL-192233. No se ejecutó SQL.

Validación local con Flutter 3.50.0. Pasaron 283 pruebas Flutter con la captura habilitada, una prueba independiente con la bandera deshabilitada y 88 contratos Python. Analyze registró 54 avisos informativos de deprecación, sin errores ni advertencias. La comparación de código con V5.7 (`2fbb306`) y V5.8 (`c8d205d`) abarcó Deshacer, sustituciones y orden de pitcheo. Las pruebas ejercitaron la captura de error y de PO/asistencia, el descarte de créditos tras una reversión existente, la clasificación del doble play tras solicitudes administrativas y la agrupación de los dos hits de titular y sustituto en el turno 3. La validación local no generó una APK ni usó los partidos de LAB.

### Deshacer doble play tras cancelación · candidato SQL

El candidato corrige la selección del evento para `swl_v57_undo_last_out` y restaura desde la versión original del doble play cuando las versiones intermedias solo corresponden a solicitudes o rechazos de cancelación. PostgreSQL 17.11 aislado confirmó restauración, cambio de entrada, permisos, bloqueo concurrente y reversión. LAB y los partidos SWL-192233 y SWL-044847 quedan pendientes de la verificación autorizada. Flutter aún requiere habilitar el recorrido tras la validación del servidor. [SQL, huellas y ensayo](../../propuestas_lab/55_v59_deshacer_cancelacion/README.md).

### Deshacer doble play tras cancelación · instalación e integración

La transacción autorizada de `16df2e4` (SHA-256 `d66d15a07ef57812f718bd5aa971acb5d3f508d7914b184a640b69055bf04c01`) quedó instalada en LAB `wgeziptdoabyicufnrfk`. Una consulta independiente después del COMMIT verificó las huellas nuevas de `swl_v57_undo_last_out` y `v57_undo_dp`, con los mismos OID, propietarios, permisos, modos de seguridad y configuración. Coincidieron las huellas de los datos verificados y las secuencias. Se conservaron 20 partidos y 510 jugadas, incluido SWL-044847 en versión 21 y SWL-192233 en versión 7.

Flutter vuelve a ofrecer Deshacer doble play al anotador de la jugada después de una solicitud o rechazo de cancelación, incluso si cambió el equipo al bate. Envía la versión vigente del marcador y LAB valida las versiones intermedias. Tras una respuesta de error, vuelve a leer la pizarra y el historial para conciliar el estado. El OUT simple conserva sus condiciones previas. Queda pendiente la prueba física con la APK consolidada.

Pasaron 284 pruebas Flutter y 88 contratos Python. La regresión de pizarra confirmó el envío de las versiones 9 y 10, la recuperación tras un rechazo del servidor por versión obsoleta, la reapertura con el doble play disponible y la retirada de la opción tras registrar Deshacer. Analyze registró 54 avisos informativos, sin errores ni advertencias. No se generó APK.

## V5.9 — corrección 02 de gestión de peloteros

Flutter recupera posición principal y secundaria desde una lectura autorizada del roster y de la ficha propia. También las presenta al preparar alineaciones. Se mantienen el registro y la edición existentes, la selección opcional de posiciones, el cierre automático del formulario y la recuperación de fichajes interrumpidos. Los mensajes de peloteros muestran el código deportivo, sin UUID de jugador ni de roster.

La alternativa por WhatsApp permite que el destinatario use su cuenta verificada o cree una, presente una invitación de un solo uso y confirme su identidad con el mánager por su conversación conocida. Se mantienen el registro por correo y el código SWL existente. El SQL propuesto limita la lectura de posiciones, protege los secretos y reutiliza los controles de vinculación de V5.8.

Pasaron 287 pruebas Flutter y 88 contratos Python. Analyze registró 54 avisos informativos, sin errores ni advertencias. PostgreSQL 17.11 aislado aprobó alta y edición, recuperación desde otra conexión, uso único, vencimiento, revocación, control de identidad, permisos y reversión. Quedan pendientes autorización del SQL, verificación de SWL-0033 y SWL-0034 en LAB y reapertura física en Android. No se consultó ni modificó LAB durante esta corrección y no se generó APK. [SQL, huellas, ensayo y reversión](../../propuestas_lab/56_v59_peloteros/README.md).

### Corrección 02 instalada y verificada en LAB

El 4 de diciembre de 2026 se ejecutó exclusivamente la transacción del commit `f82bdd7` en `wgeziptdoabyicufnrfk`, con SHA-256 `34a6a5c2ef754bb645b930b49c44188c66f1f418d8aa62c6a79e48dffe9860f6`. Una consulta independiente confirmó el COMMIT. Las huellas de las tablas verificadas y de las secuencias coincidieron antes y después, incluidos 20 partidos, 510 jugadas, 34 peloteros, 2 equipos, 4 usuarios y los vínculos. SWL-192233 y SWL-044847 conservaron sus huellas. También coincidieron las definiciones y permisos verificados de Deshacer DP y defensa del bloque 01.

SWL-0033 ya tenía SS / 2B y SWL-0034 ya tenía P / 1B antes de instalar. Ambos conservaron esos valores. Para estos dos casos el fallo observado corresponde a la recuperación o presentación del dato guardado. Queda pendiente la prueba en Android con la APK consolidada.

Las RPC `swl_v59_player_positions` y `swl_v59_whatsapp_invitation` existen en LAB, son propiedad de `postgres`, usan SECURITY DEFINER con search_path vacío y conceden EXECUTE únicamente a authenticated entre los roles cliente examinados. La tabla de invitaciones tiene RLS activo, sin políticas ni acceso directo para esos roles. La firma instalada del flujo WhatsApp no tiene parámetro de correo. El destinatario verifica el correo de su propia cuenta y el mánager confirma su identidad con el código recibido por WhatsApp. Queda pendiente una prueba de extremo a extremo desde la app. La verificación de esta instalación no emitió invitaciones ni modificó las fichas. No se generó APK.

## V5.9 — Corrección 03 · Fanático funcional

Flutter usa la proyección oficial del partido para ordenar el turno, leer la defensa vigente, resolver los corredores y reconstruir los relevos y las sustituciones. Las alineaciones indican DH y separan abridor y relevistas, sin agregar el pitcher al bate por su función defensiva. Se retiró «Última jugada» solo del Fanático y se conservó el historial. La señal de Realtime propuesta actualiza la pizarra abierta y la lista cuando cambia la versión o el estado. Los cancelados conservan el historial y quedan fuera de En vivo y de acumulados oficiales. La flecha de salida conserva la navegación vigente.

El buscador compara el nombre y el código de los equipos, y el nombre, código y roster activo de los peloteros. Los perfiles y resultados permiten cambiar favoritos, y el perfil del equipo enlaza con su roster público. Los accesos deportivos de Fanático son de consulta. La privacidad propia quedó accesible sin depender de una bandera de compilación. Las fichas con mayoría de edad y autorización acreditadas se publican por defecto, incluidas las fichas sin cuenta. Se conserva la revocación previa. Las fichas de menores o sin acreditación permanecen reservadas.

El ensayo aislado en PostgreSQL 17.11 comprobó proyección y permisos de una cuenta autenticada ajena a los mánagers, privacidad, búsqueda, cancelación, cierre oficial, publicación del aviso y reversión. Las pruebas de Flutter cubren pizarra con datos proyectados, cambios de pitcher, cancelación con historial, alineación DH y estrella. La conexión de Supabase Realtime con una cuenta independiente en Android queda pendiente tras autorizar el SQL y preparar un encuentro de prueba. SWL-192233 y SWL-044847 permanecen intactos. No se ejecutó SQL en LAB, no se generó APK y no se inició el bloque 04. [SQL, huellas y ensayo](../../propuestas_lab/57_v59_fanatico/README.md).

Validación local: 289 pruebas Flutter y 88 contratos Python aprobados. Analyze registró 56 avisos informativos, sin errores ni advertencias.

### Validación complementaria de Corrección 03

La candidata conserva las fotografías deportivas mediante una URL HTTPS aprobada explícitamente en la acreditación privada. La ficha debe seguir autorizada y visible. La autorización de la ficha por sí sola no publica imágenes. La prueba autenticada comprobó búsqueda por nombre, código y equipo, roster activo, nombres de la pizarra, foto aprobada, exclusión de fotos privadas, ocultamiento previo y revocación. Se conserva la protección de menores y fichas sin acreditación.

PostgreSQL 17.11 aislado instaló primero las transacciones de las Correcciones 01 y 02. Al aplicar la candidata 03 coincidieron las huellas de tablas previas, secuencias y funciones ajenas a la corrección. Pasaron los controles de dependencias, permisos, RLS, señal de Realtime y reversión. La reversión conservó la acreditación y su foto aprobada. Pasaron 88 contratos Python. Esta revisión no modificó Flutter.

La última línea base registrada de LAB incluye 20 partidos, 510 jugadas y 34 peloteros. El cotejo actual de LAB, las huellas de SWL-192233 y SWL-044847 y la comprobación posterior al COMMIT quedan para la instalación autorizada. No se ejecutó SQL en LAB, no se inició Corrección 04 y no se generó APK. [Transacción revisada, huellas y ensayo](../../propuestas_lab/57_v59_fanatico/README.md).

### Corrección 03 instalada y verificada en LAB

El 4 de diciembre de 2026 se ejecutó exclusivamente la transacción autorizada del commit `bd74ebfbc896c29ac334088f38d4032a561609bf`, SHA-256 `7b1fabd4eb86306e8e52d6aabefc7e094a316adc89198ecc59959d82c74530e5`, en `wgeziptdoabyicufnrfk`. La transacción incluyó comprobaciones de dependencias y permisos antes de confirmar. Una consulta posterior independiente confirmó el COMMIT y la coincidencia de las huellas de las tablas y secuencias cotejadas. Se conservaron los 20 partidos, 510 jugadas y 34 peloteros, los equipos, usuarios, estadísticas, vínculos e identidades. Las huellas de SWL-192233 y SWL-044847 y las definiciones y permisos cotejados de las Correcciones 01 y 02 coincidieron antes y después.

Las nuevas RPC públicas de Fanático son de lectura, pertenecen a `postgres`, usan `SECURITY DEFINER` con `search_path` vacío y conceden ejecución al rol cliente `authenticated`. Las funciones auxiliares privadas y la tabla de acreditación carecen de acceso directo para los roles cliente. La tabla de avisos tiene RLS, concede lectura al rol autenticado y está en `supabase_realtime`. La instalación no acreditó perfiles ni autorizó fotografías. Queda pendiente la prueba física de Realtime con una cuenta Fanático independiente durante el piloto de la APK consolidada.

## V5.9 — Corrección 04 · Rediseño del Fanático y publicidad

La agenda incorpora el logo oficial y una barra inferior con En vivo, Próximos, Resultados, Favoritos y Buscar. Los cancelados se consultan desde Resultados. En vivo destaca el primer partido según la prioridad de favoritos y coloca el banner entre ese partido y el resto de encuentros. Las tarjetas adoptan dos columnas desde 680 dp de ancho de contenido. La agenda, el roster público, los resultados del buscador, los favoritos, el orden al bate, los lanzadores y las estadísticas agrupadas empiezan cerrados. Las actualizaciones conservan el estado de los grupos montados. Los datos, perfiles y controles deportivos mantienen las fuentes y permisos de la Corrección 03.

La pizarra del Fanático conserva un banner debajo del historial de Jugadas, con formato 320 × 50 dp de referencia. Se mantiene la prioridad de patrocinio directo, AdMob de prueba cuando corresponda y exista consentimiento, y promoción SWL. El enlace de WhatsApp existente sigue disponible para patrocinadores. Se conserva la navegación de salida de la pizarra.

La comparación visual con `bd74ebf` usa el motor de pruebas de Flutter en vistas de 360 × 800 y 1024 × 900 dp. Las vistas muestran la navegación inferior, el banner integrado y las tarjetas en dos columnas al desplegar la agrupación en tableta. Las capturas usan respuestas de prueba y no representan encuentros de LAB. Quedan pendientes la validación física Android, el recorrido de publicidad y consentimiento en dispositivo, y la conexión Realtime con una cuenta independiente. No se generó APK intermedia.

Validación del rediseño: 291 pruebas Flutter y 88 contratos Python aprobados. La prueba independiente de la bandera defensiva desactivada también pasó.

## V5.9 — Corrección 05 · Interfaz general y experiencia de usuario

Las secciones de Agenda, perfiles, equipos, favoritos y estadísticas intervenidas arrancan cerradas. Conservan su estado al actualizar los datos y vuelven a cerrarse al salir y regresar a la pestaña. El marcador activo y sus controles esenciales siguen visibles. Los gestos de recarga de las tres experiencias conservan su acción sin mostrar un indicador giratorio. El filtro de estadísticas conserva la última consulta exitosa hasta recibir la nueva y distingue un fallo de conexión de un resultado vacío.

La Agenda de Mánager usa hora dominicana para programar y mostrar los encuentros. Los próximos se ordenan por fecha y hora ascendente. Los resultados y el historial se muestran del más reciente al más antiguo, con la programación como fecha deportiva cuando está disponible. En listados donde la proyección instalada solo expone la fecha de registro, se usa ese dato sin deducir una fecha de juego. El Fanático mantiene la prioridad de equipos favoritos y ordena cronológicamente dentro de cada grupo. Las tarjetas de Agenda de Mánager y Fanático aprovechan dos columnas en tabletas, y el marcador por entradas del Box Score mantiene el desplazamiento horizontal con márgenes compactos y nombres de equipo acotados.

Se ajustaron los acentos del Hub y Agenda al amarillo de SWL. Los colores de eventos deportivos siguen diferenciando la jugada. El selector de equipos conserva el código SWL y evita mostrar identificadores internos cuando falta ese código. El registro ordinario de peloteros pasa directamente de la validación al envío, conserva los permisos y el reintento de fichaje, mantiene la confirmación de vinculación propia y cierra al confirmarse el registro y fichaje. Nombre y apellido son obligatorios. Dorsal, posiciones y fotografía siguen siendo opcionales.

Se compararon las ramas V5.7 (`2fbb306`), V5.8 (`c8d205d`) y el corte V5.9 (`3312630`). El logo oficial coincide byte por byte. El workflow LAB conserva `SWL_V59_FIELDING_ENABLED=true` para la APK consolidada. Las pruebas de V5.9 cubren defensa, Deshacer doble play, posiciones secundarias, WhatsApp, orden de sustituciones, pizarra de consulta, privacidad, favoritos, publicidad y navegación. El contraste de ramas fue de código y recursos.

Validación local: 297 pruebas Flutter, 88 contratos Python y una ejecución independiente con la bandera defensiva desactivada. Las capturas de teléfono y tableta usan datos de prueba renderizados por Flutter. Quedan pendientes el recorrido físico Android y Realtime con una cuenta Fanático independiente en LAB. No se ejecutó SQL, no se generó APK y no se inició la Corrección 06.

## V5.9 — Corrección 06 · Alineaciones preguardadas

El editor de partido incorpora un grupo cerrado por defecto para gestionar y cargar plantillas por equipo. Permite guardar el borrador deportivo válido con un nombre, duplicar, renombrar, actualizar expresamente, elegir predeterminada y eliminar con confirmación. La última alineación se recupera de otro encuentro ya iniciado del equipo. Las plantillas se copian al editor. Sustituir un jugador fuera del roster conserva la posición y el turno, sin cambiar la plantilla original. El guardado del partido conserva las validaciones y permisos del motor vigente.

La [transacción candidata y su reversión](../../propuestas_lab/58_v59_alineaciones/README.md) pasaron un ensayo aislado PostgreSQL 17.5 con RLS, permisos, revisión obsoleta, persistencia tras reiniciar el motor, dos equipos, DH, turnos 12 y 13 y preservación de datos deportivos. Una revisión más reciente leída en un segundo paso del editor no habilita sobrescribir una plantilla cargada antes. LAB sigue pendiente de autorización expresa, instalación y prueba física en dos dispositivos. No se generó APK.

Validación automatizada: 300 pruebas Flutter, 88 contratos Python y una prueba independiente de la bandera defensiva desactivada. La prueba del editor comprueba el guardado explícito, la revisión al pasar al orden al bate y el reemplazo de un pitcher fuera del roster conservando DH y turnos adicionales.

### Instalación de la Corrección 06 en LAB

El 4 de diciembre de 2026 se instaló la transacción autorizada del commit `257ae17abc24a5d5f6c59390d67627d7ee358c44` en `wgeziptdoabyicufnrfk`, PostgreSQL 17.11. El SHA-256 calculado sobre el archivo del commit coincidió con `071c17ed7b26a1417bc5d05e71054ebdb8a5b70e6155afe956d87e2329a5d586`. Se verificaron dependencias, RLS, propietarios, permisos de cliente y funciones privadas antes de confirmar. En LAB, `service_role` tiene EXECUTE sobre la RPC pública por el permiso predeterminado del esquema. La llamada con ese rol y sin usuario autenticado fue denegada por la función. La tabla y el auxiliar quedaron sin privilegios directos para `service_role`, `anon` y `authenticated`.

Una consulta independiente confirmó la RPC instalada con RLS y cero plantillas. Las huellas de las tablas deportivas e identidades cotejadas y de las secuencias permanecieron iguales, incluidos 20 partidos, 510 jugadas, 34 peloteros, alineaciones, equipos y usuarios. Coincidieron las huellas de SWL-192233 y SWL-044847. Queda pendiente la validación física de recuperación de plantillas con dos dispositivos.

## V5.9 — Corrección 07 · Sistema de notificaciones

Flutter incorpora centro de notificaciones, contador, historial, preferencias, navegación y consentimiento Android. El adelanto enlazado a un encuentro confirmado requiere respuesta del rival y el cliente conserva el editor de alineaciones. El [paquete candidato](../../propuestas_lab/59_v59_notificaciones/README.md) contiene transacción, SHA-256, ensayo PostgreSQL, reversión y worker FCM HTTP v1 con prueba simulada. Incluye destinatarios por cuenta, privacidad de avisos administrativos, recordatorios, revocación de tokens y deduplicación por evento y dispositivo.

El backend 07 requiere autorización independiente. Siguen pendientes el despliegue del worker, la configuración de secretos y del programador, y la prueba física Android en los tres estados de la aplicación y en varios dispositivos. No se ejecutó SQL de la Corrección 07 en LAB ni se desplegaron funciones. No se generó APK.

Validación local de Corrección 07: 301 pruebas Flutter, 88 contratos Python, ensayo SQL PostgreSQL 17.5 y simulación HTTP del worker aprobados. Analyze registró 60 avisos informativos. La validación física y la entrega real FCM siguen pendientes.

### Corrección 07 · Instalación detenida en prevalidación

El 4 de diciembre de 2026 se verificaron el commit autorizado, SHA-256 y PostgreSQL 17.11 de LAB. Se conservaron los 20 partidos, 510 jugadas, 34 peloteros y las huellas de SWL-192233 y SWL-044847. En el ensayo aislado, un aviso de participación siguió reclamable después de retirar al pelotero y un token conservó la cuenta anterior al fallar la revocación. No se abrió una transacción DDL en LAB. El remitente previo y el cron activo se dejan intactos. Ver [prevalidación y auditoría de configuración](../../propuestas_lab/59_v59_notificaciones/AUDITORIA-INSTALACION-LAB.md).

### Corrección 07.1 · Candidata de seguridad

Se actualizó la candidata SQL, Flutter y el remitente para invalidar la participación obsoleta y vincular la entrega a la cuenta y sesión vigentes. Pasaron los ensayos de avisos y motor con triggers en PostgreSQL 17.5 aislado, la simulación FCM y 88 contratos Python. Siguen pendientes la suite Flutter, la concurrencia real entre conexiones y la prueba física Android. El mensaje FCM de datos no se presenta en la bandeja en segundo plano en esta revisión. No hubo cambios en LAB, cron, función activa ni firma. El [paquete 07.1](../../propuestas_lab/59_v59_notificaciones/README.md) contiene las huellas y el procedimiento de transición y reversión.

### Corrección 07.2 · Presentación Android y validación

Se añadió receptor Android con control local de cuenta, sesión y vencimiento, limpieza de avisos antes del cierre de sesión, canal de sonido y vibración y apertura protegida del centro. El SQL y el remitente transportan la cuenta asociada a la sesión verificada. Pasaron el ensayo PGlite, el ensayo deportivo con triggers, la simulación de FCM y 88 pruebas Python. El workflow de V5.9 ejecuta Flutter, Analyze y la bandera defensiva sin generar APK para este push. El nuevo workflow verifica concurrencia contra PostgreSQL aislado. La recepción en dispositivo, el cambio de cuenta y los casos de detención forzosa requieren validación física. LAB y los servicios activos siguen intactos. [Paquete 07.2](../../propuestas_lab/59_v59_notificaciones/README.md)

Resultado CI de 07.2: [Flutter, Analyze, bandera defensiva y Python](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47462608982) aprobados. Los pasos de APK y firma fueron omitidos. [PostgreSQL 17.11 aislado](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47462609097) aprobó el conflicto de registro, la reclamación concurrente, la revocación previa al envío y la simulación FCM. Retirada, reincorporación y cancelación se verificaron mediante cambios de estado secuenciales. La presentación nativa todavía requiere pruebas físicas Android.


### 07.2 · Prevalidación de instalación en LAB

Se cotejaron el commit f7fa43c y el SHA-256 `571a48e9c82a4f2710aa33b5e699efddc3b48ec489c252b5381bd825b980ecbe` con el archivo autorizado. LAB reportó PostgreSQL 17.11. La prueba con conexiones independientes en PostgreSQL 17.11 aislado verificó que, después del COMMIT de la retirada o cancelación, una reclamación anterior pierde autorización, y que reincorporar genera un aviso distinto. Una mutación sin confirmar no es visible para la otra conexión por MVCC. FCM puede haber aceptado un mensaje antes de la mutación, y esa aceptación no se puede retirar desde la base.

El ejecutor perdió la respuesta al solicitar la instalación con controles previos al COMMIT. Una lectura independiente posterior comprobó que aún no existían la RPC de reclamación, la bandeja privada ni los seis triggers. No hay COMMIT confirmado. En el último cotejo había 20 partidos, 510 jugadas y 34 peloteros. Las huellas de SWL-192233 y SWL-044847 coincidieron con las anteriores. Quedan pendientes instalación verificada y cotejo posterior integral.

#### Activación futura del remitente LAB

1. Verificar acceso de lectura en Firebase al proyecto existente `softball-world-lineup`, app Android con el paquete declarado y API FCM HTTP v1; validar el permiso de envío del principal registrado y que su alcance sea el previsto para LAB. El código heredado usa HTTP v1, pero esto no acredita por sí solo la vigencia de la credencial o el proyecto del principal.
2. Confirmar el inventario de secretos de Edge Functions por nombre, sin leer valores. En Vault de LAB existe `SWL_PUSH_DISPATCH_SECRET`, candidato a reutilización si el cron vigente lo usa y se mantiene el mismo contrato de autenticación. El worker nuevo espera `SWL_NOTICE_WORKER_SECRET`, `SWL_FIREBASE_SERVICE_ACCOUNT_JSON` y `SWL_NOTICE_CUTOVER_UTC`. Comprobar si los dos primeros ya existen o pueden mapearse a credenciales LAB vigentes; la hora UTC se fija durante el corte. `SUPABASE_URL` y `SUPABASE_SERVICE_ROLE_KEY` corresponden al entorno del servidor. No se confirmaron los nombres ni valores del almacén Edge en este turno.
3. Solo con autorización específica, pausar `swl-push-dispatch-minute`, esperar las ejecuciones en curso, cotejar las colas, fijar la hora UTC y actualizar `swl-fcm-dispatch` en el mismo proyecto. Ajustar la autenticación del job existente si corresponde, realizar un envío controlado a un dispositivo LAB y reanudar únicamente ese job. Conservar las colas. En reversión, detener el job y conciliar el historial antes de volver a la versión anterior. No crear otro Firebase ni otro cron.

#### Protocolo de Android y retención

Probar dos cuentas y dos dispositivos en primer plano, segundo plano y cierre normal. Repetir tras varias horas sin abrir, con sesión próxima a vencer y vencida, después de renovar, sin conexión y tras reconectar, y tras cambiar de cuenta sin conexión. Medir varios avisos consecutivos, sonido y vibración por canal, permisos concedidos y denegados, recordatorios de partido y duplicados en bandeja e historial. Registrar cuándo se genera, reclama y autoriza cada aviso y cuándo llega al dispositivo sin capturar tokens. Distinguir detención forzosa de cierre normal.

TTL cero descarta mensajes que FCM no puede entregar inmediatamente; el historial interno y el push deben medirse por separado. La vinculación Android vencida suprime avisos hasta restablecerse. Antes de activar, definir y ensayar una política de TTL acotada para recordatorios que no sobreviva al evento, y renovación segura de la vinculación sin reactivar cuentas cerradas. Si se cambia el worker, reevaluar mensajes ya en tránsito, retirada y caducidad.


### 07.2 · COMMIT confirmado en LAB

El reintento autorizado aplicó en una sola operación el archivo íntegro del commit `f7fa43ca85697cf4c323afb68db94f714e1028ed`, SHA-256 `571a48e9c82a4f2710aa33b5e699efddc3b48ec489c252b5381bd825b980ecbe`, en `wgeziptdoabyicufnrfk` con PostgreSQL 17.11. La consulta independiente posterior confirmó la RPC, 6 triggers habilitados y 8 tablas con RLS. Coincidieron las huellas previas y posteriores de 41 tablas, 6 secuencias y las funciones, permisos de función y triggers preexistentes cotejados. Se mantienen 20 partidos, 510 jugadas, 34 peloteros y las huellas de SWL-192233 y SWL-044847. El remitente y el cron no se modificaron. Continúan pendientes la autorización de activación y las pruebas físicas Android. No se generó APK ni se inició V6.0.


### 07.2 · Prevalidación de activación controlada

Consulta de solo lectura en LAB. Un remitente activo, `swl-fcm-dispatch` v7, y un cron activo, `swl-push-dispatch-minute` cada minuto, job 1. El cron llama a `public.swl_push_dispatch_tick()`, que usa `net.http_post`, el secreto `SWL_PUSH_DISPATCH_SECRET` de Vault y la cabecera Authorization. La candidata espera `x-swl-worker-secret`. El remitente heredado usa FCM HTTP v1 y lee `FCM_SERVICE_ACCOUNT_JSON` y `SWL_PUSH_DISPATCH_SECRET` de Edge. Validar su presencia y vigencia por separado. En el cotejo había cero ejecuciones activas reportadas por cron, nueve registros entregados y cero pendientes en la cola anterior, cero avisos y dispositivos en el sistema nuevo. Cron registra el despacho HTTP asíncrono y no acredita por sí solo que terminaron las llamadas Edge.

El corte quedó pendiente. Hace falta verificar IAM, proyecto de la credencial, Firebase Android LAB, consumo y plan de la organización. Verificar en Firebase Configuración del proyecto → General y Cloud Messaging el proyecto `softball-world-lineup`, la app Android prevista para LAB y la API HTTP v1. En Google Cloud → IAM y administración → IAM confirmar el principal del secreto existente y el permiso `cloudmessaging.messages.create` en el proyecto destino. Compartir solo confirmación del permiso, proyecto y resultado, sin clave ni JSON. Revisar en Supabase Usage las invocaciones de Edge Functions y el margen disponible de la organización. El mismo cron a un minuto programa 43.200 tics en 30 días; no constituye una confirmación de coste cero.

Antes de activar, preparar una revisión del remitente que conserve el contrato Authorization Bearer y los nombres de secretos existentes si se confirma su vigencia. Mantener la restricción a LAB. Definir la hora de corte UTC como configuración y validar con una ejecución controlada. Cualquier cambio SQL, incluido un eventual cambio de la RPC o del wrapper, requiere autorización independiente.

La candidata usa TTL cero. FCM descarta señales que no puede entregar inmediatamente; ampliar el TTL solo resuelve la espera de transporte, pues el receptor actual comprueba cuenta, sesión y vencimiento local, pero no consulta la vigencia deportiva antes de presentar. La RPC instalada verifica la vigencia antes de FCM y no devuelve tipo ni fecha límite en el reclamo. Propuesta a validar: en recordatorios, fijar un TTL acotado por la hora de inicio y exigir revalidación antes de publicar cuando hay red; descartar si el partido empezó o se canceló; conservar el aviso interno. Para otros avisos, fijar una ventana corta según su relevancia. Renovar la vinculación solo tras confirmar que sigue activa la misma cuenta y sesión. Probar con la APK consolidada el proceso cerrado, el vencimiento, la reconexión y el cambio de cuenta sin red.

Al aprobar el corte, recuperar respaldo de la versión anterior, pausar el job 1, confirmar drenaje en cron, pg_net y registros Edge, conservar ambas colas, fijar hora UTC, actualizar la misma función, probar con destinatario LAB autorizado y reanudar el mismo job. En reversión, pausar, drenar, restaurar v7 y su contrato, conciliar entregas y reanudar el mismo job. No se modificó LAB, no se desplegó el remitente ni se generó APK.

### 07.2 · Candidata de activación con vigencia de extremo a extremo

La candidata reutiliza el Bearer y los nombres de secretos del remitente existente. El mismo `swl-fcm-dispatch` verifica el proyecto Firebase y atiende la comprobación de vigencia de Android. El recordatorio puede esperar en FCM hasta diez minutos desde su creación y nunca más allá del inicio programado. Los demás avisos tienen una ventana de dos minutos. La bandeja exige una confirmación en línea del aviso, de la sesión y de la huella del dispositivo. Cerrar sesión borra los avisos y la vinculación en el teléfono. Una sesión válida en LAB puede recibir con la app cerrada aunque haya vencido su JWT de acceso. La recepción no extiende sesiones ni inscripciones de dispositivos.

Aprobados el ensayo aislado PostgreSQL 17.11 con conexiones independientes, la simulación de FCM HTTP v1 y 88 contratos Python. El ensayo incluye cambio de horario, inicio, cancelación, expulsión de sesión, rotación y caducidad. La comprobación de Android en dispositivos queda pendiente para la APK consolidada. [Procedimiento, propuesta de solo lectura y reversión](../../propuestas_lab/59_v59_notificaciones/README.md).

La nueva RPC queda pendiente de autorización independiente. Siguen pendientes las comprobaciones externas de Firebase, IAM y cuotas. El remitente, el cron y el SQL de LAB permanecen como estaban durante la prevalidación. No se generó APK.

Resultados del commit `fbc5b1d`. [GitHub Actions](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47509975260) aprobó Flutter, Analyze, la prueba independiente de la bandera defensiva y Python. [PostgreSQL 17.11 y simulación FCM en CI](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47509975271) aprobados. El receptor y la actividad compilaron por separado con Kotlin y Android API 36, sin empaquetado Android. Una consulta de solo lectura confirmó que el único remitente de LAB sigue activo en v7 con `verify_jwt=false`. La candidata mantiene autenticación propia en ambas rutas y la configuración efectiva deberá cotejarse al activar.

### 07.2 · RPC de vigencia instalada en LAB

El 5 de diciembre de 2026 se ejecutó la transacción autorizada del commit `fbc5b1d5a151b11ba1cd5d6245c5ed52d4f7415a` en `wgeziptdoabyicufnrfk`, PostgreSQL 17.11. SHA-256 `eaa553efa7f0587c0d5345c1425e70d3901133cbc6da4dcb63ca0a27810ecacb`. Consulta independiente confirmó el COMMIT y los permisos efectivos de `swl_v59_notice_window`: `service_role` habilitado, `authenticated` y `anon` denegados, dueño `postgres` y `search_path` vacío. Coincidieron las huellas de 52 tablas, secuencias y funciones previas con sus propietarios y permisos. Se conservaron 20 partidos, 510 jugadas y 34 peloteros, incluidos SWL-192233 y SWL-044847. Cola anterior con 9 entregas y 0 pendientes. Centro nuevo con 0 avisos, 0 dispositivos y 0 entregas al verificar.

Remitente activo `swl-fcm-dispatch` v7 y cron `swl-push-dispatch-minute` activo, job 1 por minuto. Se recuperó el código v7 para reversión, SHA-256 del fuente `ee184291190b185664961ac89674dfeee8ae0d9d962f190d5e1f51e79e88604b`. El panel de Edge Functions pidió inicio de sesión. Siguen pendientes el cotejo privado de la cuenta del JSON existente y la configuración de la hora UTC de corte. El cron y el remitente siguen operativos durante la espera. Se registró el margen comunicado de 481.850 invocaciones del ciclo y el estimado de 43.200 tics por 30 días más una invocación por comprobante Android validado. La auditoría 08 puede partir del escenario documentado cuando se complete la activación. Las pruebas físicas Android se reservan para la APK consolidada.

### Corrección 07 cerrada para auditoría 08 · Remitente activo en LAB

Corte `2026-12-05T11:01:09.466Z`. Se pausó el job 1, se comprobó que no quedaban ejecuciones ni solicitudes en pg_net y que la última llamada anterior al corte había respondido HTTP 200. Coincidió la huella del secreto Bearer en Vault y Edge. Se guardó el instante de corte en `SWL_NOTICE_CUTOVER_UTC`. Con el cron pausado se usó temporalmente la compilación diagnóstica v9 del mismo remitente. Confirmó que el JSON desplegado pertenece a la cuenta autorizada y que FCM HTTP v1 y la RPC respondían correctamente. FCM devolvió 200 en modo `validate_only`, sin enviar avisos. La versión final v10 usa el fuente exacto de `fbc5b1d` y conserva `verify_jwt=false` del gateway, con Bearer validado en la aplicación.

La llamada de despacho autorizada devolvió 200 con 0 procesados. Bearer incorrecto, comprobante inválido y comprobante firmado para un aviso inexistente devolvieron 403. Se reanudó el mismo job 1. El ciclo de las 11:02 UTC completó con HTTP 200 y 0 procesados. Una sola función activa y un solo cron para este flujo. Se conservaron ambas colas, con 9 entregas heredadas, 0 pendientes heredadas y 0 avisos, dispositivos y entregas del centro nuevo al verificar. Coincidieron de nuevo las huellas de datos deportivos, funciones y secuencias registradas antes de la instalación. [Fuente v7 para reversión](../../propuestas_lab/59_v59_notificaciones/worker/rollback-v7/index.ts).

La auditoría 08 parte de v10 activa y de las pruebas automatizadas aprobadas. Mantener como pendientes la aceptación de un comprobante de un aviso real, recepción Android con la APK consolidada en primer plano, segundo plano y con la aplicación cerrada, reconexión, caducidad, cambios de agenda y cambio de cuenta. Con el centro vacío, la prueba en LAB no midió entrega real ni duplicados de bandeja. Presupuestar 43.200 invocaciones cada 30 días para el cron, más una por cada petición de comprobación desde Android. No se generó APK.

## V5.9 · Corrección 08 · Auditoría y protocolo de piloto

La [matriz de las siete correcciones, protocolo físico y acreditación de fichas sintéticas](SWL-V59-AUDITORIA-08.md) queda disponible. [Auditoría aislada](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47514262111) aprobó los siete trabajos. La primera ejecución corrigió dos fallos de preparación de CI, roles compartidos entre clústeres y dirección de loopback del fixture de peloteros. Motor histórico y actualizado, Deshacer tras cancelación, peloteros, Fanático, plantillas, notificaciones, concurrencia y simulación FCM aprobaron en los entornos indicados. El logo oficial coincide byte a byte con V5.7 y V5.8. El bundle cotejado con la APK V5.8 no tuvo gráficos faltantes ni cambiados.

La revisión de interfaz detectó mensajes heredados con identificador interno al crear equipo y textos de excepción al rechazar una sustitución y en otras rutas de inicio y pizarra. El commit `29698dd` los reemplazó por mensajes de usuario. El [CI de ese corte](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47514641905) aprobó 301 pruebas Flutter, bandera defensiva desactivada por separado, 88 contratos Python y Analyze con 60 avisos informativos sin errores ni advertencias. [ZIP de fuentes del corte corregido](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47514641905/artifacts/15929804891). La ejecución firmada anterior `47514493810` corresponde a `574950e`, anterior a la corrección de estos mensajes. El control de aprobación rechazó detenerla. Queda pendiente confirmar la entrega firmada del corte corregido.

El catálogo LAB conservó al inicio y en la revisión posterior 20 partidos, 510 jugadas, 34 peloteros, 24 alineaciones, 281 eventos de pitcheo, dos equipos, cuatro usuarios, cuatro identidades Auth y una vinculación deportiva. El panel confirmó un cron activo y una ejecución satisfactoria. El catálogo Edge confirmó un solo remitente v10. No se ejecutó SQL en LAB. Para SWL-192233 y SWL-044847 y las secuencias se conserva la última comprobación por huella de la Corrección 07. El asesor de LAB marcó privilegios de tres funciones heredadas para `anon`, funciones `SECURITY DEFINER` accesibles por `authenticated` y la configuración de protección de contraseñas. Son hallazgos de catálogo y requieren revisar su alcance antes de producción. No se cambiaron permisos de LAB. La validación física por roles, Realtime, publicidad, permisos de Backoffice y entrega Android queda pendiente de confirmación del piloto.

El [intento firmado previo](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47514493810) terminó con instalación limpia y actualización sobre la APK V5.9 original aprobadas en el emulador. La APK de ese intento pesa 71.532.657 bytes, +886.212 frente a V5.8 y +410.856 frente a la primera V5.9. SHA-256 `32d332d0c25b01dbc9b801c7588134cd39ed92bc3a0fbff2323db7a1e35695b0`. Certificado LAB SHA-256 `266b0773d8d71ee0b711f9a37172538703efadb8debdad14cf3ef95151609c04`. Corresponde a `574950e` y carece del ajuste posterior en `29698dd`. La entrega consolidada corregida sigue pendiente por el límite de una compilación firmada y la decisión solicitada al propietario.

### Entrega consolidada LAB definitiva · 5 de diciembre de 2026

La autorización del propietario deja la ejecución `47514493810` como evidencia histórica. Se conserva su historial. La compilación definitiva [47548561321](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47548561321) usa el commit `f2534cc2201b56b34fd75b1cf1f5efb6e1bd0dfe`. El corte de código corregido es `29698ddda2830e37b69fb261b7dc095fb76f65e6`. Entre ese corte y la compilación solo varía el Registro Maestro. El ZIP interno verificado lleva el commit exacto de compilación incrustado por `git archive`.

- [APK LAB](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47548561321/artifacts/15945196335), [ZIP de fuentes](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47548561321/artifacts/15944920712) y [evidencia Android](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47548561321/artifacts/15944947385).
- APK SHA-256 `acbf08e00a059ab2b57802ffd0eade5f939c527c4d46b8600ab91da044453828`. Certificado permanente LAB SHA-256 `266b0773d8d71ee0b711f9a37172538703efadb8debdad14cf3ef95151609c04`. Paquete `com.softballworld.lineup.softball_world_lineup`. Versión 5.9.0, código 4. Peso 71.532.657 bytes. Frente a V5.8, +886.212 bytes (+1,254 %). Frente a la primera V5.9, +410.856 bytes (+0,578 %). La diferencia se concentra en los binarios Dart AOT. La comparación de gráficos no mostró faltantes ni cambios. El logo oficial coincide con SHA-256 `5a87193207b459fd005c378347afb8f58a9f31c0b9c54b2a341609f7528aa52a`.
- En esta ejecución aprobaron instalación limpia y arranque sin red, actualización sobre la APK original V5.9 LAB de código 3 con su firma original compatible, arranque posterior y conservación de la fecha de instalación. Pasaron 301 pruebas Flutter, la prueba independiente de bandera defensiva, 88 contratos Python y Analyze con 60 avisos informativos. Se mantienen las evidencias de los siete ensayos aislados sobre el código auditado. Banderas activas en el binario de LAB: defensa individual, Backoffice y AdMob de prueba.
- En la APK descargada se cotejó el SHA-256 con CI, se verificó el receptor de avisos 07.2 en DEX y manifiesto, y se confirmó el proyecto Firebase LAB en recursos. En las tres arquitecturas están los nuevos textos de creación de equipo, autenticación y sustitución. La frase heredada que mostraba el identificador al crear equipo ya no aparece. Los recorridos completos con cuentas reales, Realtime y FCM físico quedan para el [protocolo de piloto](SWL-V59-AUDITORIA-08.md#protocolo-físico-en-orden). Esta compilación no ejecutó SQL ni modificó LAB, Firebase, el cron ni el remitente.

### Primera ronda física V5.9 · Correcciones en curso

La base del piloto fue la ejecución 47548561321. El inventario actualizado registra 23 partidos, 559 jugadas, 34 peloteros, 2 equipos, 4 usuarios, 4 identidades Auth y 1 vinculación deportiva. El diagnóstico de registro, las propuestas separadas, su reversión y los pendientes están en el [primer corte del piloto](SWL-V59-PILOTO-CORRECCIONES.md). Se conservan SWL-192233, SWL-044847 y SWL-723115. No se instaló SQL en LAB ni se compiló una APK intermedia.

El primer corte de código pasó 302 pruebas Flutter, 88 contratos Python y las regresiones aisladas. LAB confirmó en registros que el rechazo de PF-01 provino de la validación de posición principal. El alta atómica, las correcciones de búsqueda y el inicio anticipado cuentan con propuestas SQL independientes pendientes de autorización. La ficha pública sigue sujeta a acreditación y LAB registra cero acreditaciones activas. Véase el inventario, la evidencia y el alcance pendiente en [Correcciones del piloto](SWL-V59-PILOTO-CORRECCIONES.md).

### Continuidad de correcciones físicas V5.9

La lectura autorizada de LAB confirmó los recuentos y registró secuencias y huellas en el [dossier PF-01, PF-16 y PF-21](SWL-V59-PF-INVENTARIO-LAB.md). Las tres propuestas permanecen pendientes de instalación. Se prepararon el flujo de solicitud PF-02 con código SWL y revisión privada, y el registro de autorización PF-11 desde el roster, con [procedimiento de fichas sintéticas](../../propuestas_lab/63_pf_visibilidad/README.md). Se añadieron el diamante interactivo de captura explícita y cambios en el orden de columnas del Box Score. No se emitió una APK.

Los 88 contratos Python del segundo corte pasaron. El primer ensayo PF-11 detectó un identificador reservado en PostgreSQL y se corrigió en `87c664d`. Los nuevos ensayos PF-02 y PF-11 se ejecutan por cambios en sus propuestas SQL. Quedan pendientes las confirmaciones de CI y del piloto. PF-15 continúa abierto. La autorización PF-11 está disponible al gestionar el roster y aún falta incorporarla al registro inicial.

En dos instancias desechables de PostgreSQL 17.11 pasaron los ensayos de Peloteros y de Fanático. PF-02 comprobó que el código SWL permite solicitar, que la aprobación es exclusiva del administrador y que la reversión conserva el vínculo confirmado. PF-11 comprobó que una ficha adulta sin cuenta vinculada pasa de reservada a visible en la búsqueda pública después de registrar la autorización, que un usuario ajeno no puede publicarla y que el retiro elimina la proyección sin borrar la auditoría. PF-16 volvió a pasar con búsquedas numéricas, por código y sin distinguir acentos. Las comprobaciones maniobraron solamente con fichas sintéticas.

### Tercer corte del piloto

- El segundo corte tuvo dos fallos del diamante por dimensiones intrínsecas en el diálogo. La corrección `0f0032a` pasó 302 pruebas Flutter, la comprobación independiente de la bandera y 88 contratos Python en la ejecución 47652059291. Analyze terminó con 61 hallazgos bajo los umbrales vigentes. La matriz anterior 47650767112 pasó sus siete trabajos.
- PF-21 difiere la generación de recordatorios cuando el inicio tiene bloqueado el partido. PostgreSQL 17.11 con conexiones independientes confirmó el inicio con COMMIT, el inicio con ROLLBACK y la invalidación al iniciar tras emitir. Propuesta y huellas actualizadas en el dossier.
- PF-11 permite registrar la autorización en el mismo alta gestionada por el mánager. Si no se verifica mayoría de edad o falta consentimiento, el alta normal conserva la ficha reservada según el contrato existente. En PostgreSQL 17.11 pasaron alta, reintento sin duplicar y retiro sin reactivación al reintentar. La creación y vinculación de ficha propia mantiene su flujo anterior. Pendientes instalación, pruebas LAB de proyección con Fanático independiente y capturas físicas del diamante.

La matriz 47701545608 aprobó sus siete trabajos sobre `30e2c6e`. El paso Flutter, Analyze y contratos de la ejecución 47701545518 también terminó correctamente. El ensayo de concurrencia de notificaciones 47701443654 pasó sobre la revisión de PF-21. No hubo instalación SQL en LAB ni compilación de APK. Continúan abiertas las demás observaciones del mandato, la integración defensiva de jugadas restantes y la revisión completa de Box Score y acumulados.

### Continuidad del tercer corte

El [dossier único](SWL-V59-PF-DOSSIER-AUTORIZACION.md) reúne los seis pares de archivos, hashes calculados sobre Git y el orden de instalación. La [matriz PF-01 a PF-21](SWL-V59-PF-MATRIZ.md) separa código, pruebas, SQL, validación física y desarrollo pendiente. Pizarra prioriza partidos en juego y agrupa en desplegables programados, finalizados, resultados oficiales, cancelados y otros, con etiquetas en español. La consulta conserva su orden por creación hasta integrar la fecha deportiva. No se ejecutó SQL en LAB.

La ejecución 47702760764 del commit `f4a9124` aprobó 304 pruebas Flutter, la comprobación independiente de la bandera defensiva y 88 contratos Python. Analyze terminó con 61 hallazgos bajo los umbrales vigentes. La validación física de Pizarra sigue pendiente.

### Consolidación SQL y continuidad del piloto

Los [archivos consolidados](../../propuestas_lab/66_pf_consolidada/README.md) conservan el orden acordado y se ensayaron juntos en PostgreSQL 17.11. Se validaron ROLLBACK ante pérdida inyectada de una jugada, alta concurrente, consulta de Fanático independiente, carrera de inicio con recordatorios y reversión conjunta. La línea base se toma dentro de cada transacción y se valida antes del COMMIT. Queda pendiente la comprobación previa del catálogo exacto e inventario actualizado en LAB con autorización.

Pizarra muestra equipos, código, fecha del estadio y marcador. Usa la programación de retos vinculados y orden ascendente para próximos y descendente para histórico. Los encuentros sin programación registrada recurren a su fecha de creación en el historial. Conserva la prioridad de los activos y las secciones desplegables. No se ejecutó SQL en LAB ni se generó APK. La [matriz de las 21 incidencias](SWL-V59-PF-MATRIZ.md) sigue abierta.

La ejecución [47704131747](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47704131747) aprobó sus ocho trabajos, incluido el ensayo consolidado. La ejecución [47704131744](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47704131744) aprobó el paso Flutter, Analyze y contratos. Los archivos SQL autorizables están fijados en `a951c8b1eb7e8260e97c7936ee44f33cfb9ed3ce` y sus hashes se cotejaron sobre Git.


### Prevalidación de la instalación consolidada en LAB

Instalación detenida antes de ejecutar el archivo autorizado. Se verificaron el commit `a951c8b1eb7e8260e97c7936ee44f33cfb9ed3ce`, SHA-256 `6ee363c4fcc0d4354e94f42dbe3c3f8bf5932b08c996e3a756cc440a5c1e973b`, proyecto `wgeziptdoabyicufnrfk` y PostgreSQL 17.11. Las siete funciones que se reemplazarían coinciden por huella de cuerpo con la reversión archivada. La dependencia PF-02 `swl_private.v58_check_link_issuer(uuid,uuid,uuid,uuid)` difiere de la fixture. LAB usa `swl_private.v58_owner(p_team)`, mientras que la fixture consulta `teams.created_by`. MD5 LAB `3b70bcc9481930facaca7e1740c0db3a`, fixture `b13d631ec4a7e7378f0eed3897b46d20`. Solo se realizaron lecturas con ROLLBACK.

La línea base registró 23 partidos, 559 jugadas, 34 peloteros, 2 equipos, 36 entradas de roster, 28 alineaciones, 11 retos, 4 usuarios, 4 identidades Auth, 1 identidad deportiva, 41 avisos y 0 recordatorios. Coinciden las nueve huellas de SWL-192233, SWL-044847 y SWL-723115 con el inventario. Las secuencias deportivas mantienen los valores del dossier y `auth.refresh_tokens_id_seq` está en 321. Se observó un partido en estado En juego sin jugadas, SWL-509854. Se verificó un remitente activo v10 y un cron activo. La matriz mantiene el estado SQL pendiente. No se generó APK.

### Resolución aislada de PF-02

El ensayo consolidado de PostgreSQL 17.11 reproduce los cuerpos LAB de `v58_check_link_issuer` y `v58_owner`, valida sus huellas y comprueba el acceso efectivo desde anon, authenticated y service_role. Un equipo sintético con propietario designado distinto del creador verificó la regla especial para solicitantes mánager. Pasaron los rechazos por usuario ajeno, fanático, correo sin verificar o cambiado, autoaprobación y revocación de administración. Dos solicitudes de la misma cuenta dejaron una sola pendiente. Dos aprobaciones dejaron un solo vínculo. Se conservaron el vínculo y las identidades anteriores al revertir. La discrepancia correspondía a la fixture anterior. Los bytes de los archivos autorizados siguen idénticos. LAB se consultó exclusivamente en lectura y la instalación sigue pendiente.


### Intento de instalación consolidada

La prevalidación confirmó PostgreSQL 17.11, el SHA-256 autorizado, los cuerpos PF-02 y las nueve huellas de los partidos protegidos. Se observaron cero sesiones activas y SWL-509854 en juego sin jugadas. El entorno se desconectó durante la llamada de instalación y no devolvió un resultado. Una consulta independiente confirmó que la RPC PF-02 y la tabla de auditoría seguían ausentes, con 23 partidos, 559 jugadas y 34 peloteros. No se confirmó el COMMIT. La matriz sigue en SQL pendiente. La desconexión también impidió continuar la implementación independiente.


### Reintento de instalación consolidada

La prevalidación en solo lectura confirmó PostgreSQL 17.11, ausencia de PF-02, equivalencia de las dos funciones de vinculación y coincidencia de las nueve huellas protegidas. Se recalculó el SHA-256 del archivo exacto del commit autorizado. El conector respondió `declined` a la nueva solicitud. La lectura independiente posterior coincidió con la línea base: 14 huellas de tablas, las nueve huellas de los partidos y seis secuencias. La RPC PF-02 sigue ausente. No se confirmó COMMIT y la matriz sigue en SQL pendiente. No se ejecutó la reversión ni se generó APK.


### Verificación tras respuesta vacía del conector

LAB en PostgreSQL 17.11 conservó las 14 huellas de tablas, las nueve de SWL-192233, SWL-044847 y SWL-723115, y las seis secuencias. Las funciones y ACL consultadas permanecían en el estado previo a la propuesta. Las cuatro RPC nuevas y las tablas privadas PF estaban ausentes. Al enviar dos veces la transacción exacta con el SHA-256 autorizado, el conector devolvió `expired` de inmediato en ambas llamadas. La comprobación independiente volvió a confirmar ausencia de PF-02 y de su tabla de solicitudes. Instalación pendiente, sin COMMIT aplicado ni APK.

### Avance independiente con PF-02 suspendida

PF-02 conserva implementación, ensayos y SHA-256. Su instalación y validación física permanecen pendientes. Pizarra selecciona al responsable del error en el diamante y conserva el error de equipo cuando el mánager deja al defensor sin identificar. Box Score y exportaciones usan la hora del estadio dominicano. La propuesta PF-13 acredita un PO al receptor vigente cuando un STRIKE completa la aparición. Usa la mitad registrada en el evento y la tabla privada existente. El ensayo PostgreSQL 17.11 verificó ambas mitades, tercer out, strike parcial, foul, receptor ausente, ocultación de créditos en la proyección ante UNDO_OUT, permisos y reversión. La reversión conserva los créditos ya anotados. No se ejecutó SQL remoto. El [inventario SQL](SWL-V59-SQL-PENDIENTE.md) y la [matriz](SWL-V59-PF-MATRIZ.md) documentan dependencias y pendientes.

### Estadísticas compartidas y exportación de roster

PF-15 comparte las gráficas AVE y ERA entre el perfil de equipo de Mánager y Fanático y la vista de Pelotero. Los puntos proceden de resultados oficiales y omiten tasas indeterminadas. El perfil de equipo muestra PO, asistencias, errores y doble plays acreditados como mínimos disponibles. PF-07 permite seleccionar participantes del roster activo, añadir el nombre de un torneo y compartir PDF con logo oficial o un libro Excel por el menú del sistema. La exportación solo incluye campos deportivos y se verifica la autorización de roster antes de leer y antes de compartir. Quedan pendientes validación física, documento privado opcional, metadatos de gerente y logo de equipo, y la verificación del flujo WhatsApp. PF-02 continúa suspendida con su archivo autorizado intacto.


El paso Flutter, Analyze y contratos aprobó sobre `7522bcc` en [GitHub Actions 47839207195](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47839207195), incluidas las regresiones de Excel, PDF y exclusión de históricos incompletos en las gráficas. La prueba física de compartir y la autorización de documentos privados siguen pendientes. No se ejecutó SQL en LAB.


### Cierre de alcance y ejecución por bloques

V5.9 conserva las 21 observaciones aprobadas. Orden de trabajo: motor y estadísticas; registro, vinculación y proyección deportiva; gestión de roster y encuentros; interfaz de roles; notificaciones; Backoffice; integración y auditoría. PF-02 sigue pendiente de instalación y prueba física, con reintentos suspendidos. Los SQL conservan sus autorizaciones específicas.

En PF-15, el acumulado incluye las apariciones de sustitutos que tienen créditos defensivos vigentes aunque no figuren en la alineación final. Los perfiles muestran cuántos partidos aportan créditos. Se añadió una regresión para comparar Pelotero y Equipo y excluir un out deshecho. Los créditos siguen expresados como mínimos confirmados. Este avance no cierra todavía el motor, Box Score ni las pruebas físicas. No hubo SQL en LAB ni compilación de APK.

### Box Score y acumulados del primer bloque

Box Score y sus exportaciones comparten el detalle de bateo: conservan hits y carreras oficiales del equipo, identifican a los sustitutos y muestran como mínimos los créditos que se pueden atribuir en historiales parciales. Si los hits anotados superan los oficiales, las cifras individuales afectadas quedan indeterminadas. En defensa, la tabla compartida añade un total de créditos confirmados. El acumulado usa la misma conciliación de hits y conserva el total oficial del equipo aunque falte el detalle individual. Se agregaron regresiones de cobertura completa, parcial y contradictoria. Permanecen pendientes la prueba física de PDF e imagen, la instalación del crédito al receptor y las áreas que dependen de datos de LAB. No se ejecutó SQL en LAB.


El paso [Flutter, Analyze y contratos 47851685389](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47851685389) aprobó en `e5d9450`. La regresión de exportación confirma que el PDF y la imagen por equipo excluyen pitcheo sin equipo confirmado. El informe global conserva ese histórico. Continúan pendientes la comprobación física, la habilitación autorizada del crédito automático al receptor y la conciliación de los registros de LAB que carecen de evidencia. PF-02 permanece suspendida.

### Gestión deportiva independiente

PF-06 incorpora el documento opcional en Mi perfil de Pelotero. El contrato guarda el número cifrado y solo devuelve tipo y estado a su titular. PF-07 añade la fecha del estadio y el nombre del mánager a PDF y Excel. PF-08 incorpora un directorio en Agenda con consulta, registro pendiente de revisión, ubicación compartible y captura puntual por GPS Android. Pasó el ensayo de PostgreSQL 17.11 en una base desechable con datos sintéticos. Quedan pendientes las pruebas físicas de GPS, PDF y WhatsApp, la autorización de las propuestas, el logo de equipo en el roster, la exportación privada consentida de documentos, las fotografías, el mapa embebido y la integración persistente del estadio con los partidos. El bloque 1 conserva pendientes el SQL del receptor y validación física. PF-02 sigue suspendida. No se instaló SQL ni se generó APK.


El paso Flutter, Analyze y contratos pasó en [47862783477](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47862783477) sobre `1ba810c39616bb1649d49fd2c993cd587738dac3`. El ensayo de PF-06 y PF-08 corrió localmente en PostgreSQL 17.11. Los manifiestos SHA-256 corresponden a la instalación y reversión de cada propuesta en ese commit. No se validó el GPS en Android físico ni se ejecutó una compilación de APK. PF-11, PF-18 y PF-20 siguen pendientes de continuación.

### Consentimiento y exportación privada

PF-06 ya ofrece captura privada en la ficha de Mi Equipo para el mánager autorizado, incluso sin cuenta vinculada del pelotero. PF-07 incorpora los escudos oficiales en PDF y Excel cuando está disponible el del equipo. La exportación privada es optativa, exige autorización de exportación vigente para todos los seleccionados y conserva el menú de compartir. La propuesta 70 separa captura y exportación, cifra y audita sin almacenar el número en la auditoría. Pasó el ensayo aislado. Queda pendiente la configuración operativa de Vault, la política de retención y la interfaz de revisión de consentimientos. PF-08 incorpora Waze junto a Google Maps y compartir. Mapa embebido, foto, revisión y vínculo persistente siguen pendientes. No se ejecutó SQL en LAB ni se generó APK.


El paso Flutter, Analyze y contratos pasó en [47912302596](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47912302596) sobre `03c9003a9fbdf109021a19dfe03a26f7ff3ea77c`. El ensayo aislado PostgreSQL 17.11 de la propuesta 70 aprobó captura sin cuenta vinculada, separación de alcances, revocación, auditoría y reversión. El uso de Waze, PDF y Excel requiere validación física. PF-11, PF-18 y PF-20 no avanzaron en este corte.

### Estadio persistente y consulta compartida

PF-08 conserva el identificador del estadio elegido al enviar un reto desde Agenda. La transacción propuesta guarda esa referencia junto con el nuevo reto. La ficha de partido de los tres roles consulta la ubicación proyectada, con foto opcional aprobada y enlaces Google Maps, Waze y compartir. Un estadio pendiente solo se puede consultar en el directorio del equipo autorizado. La aprobación y la revocación pasan por una RPC de servidor con auditoría. El ensayo aislado cubrió permisos, vínculo atómico, estados de publicación, foto, revocación y conservación al revertir. Quedan pendientes el mapa interactivo, carga de fotos y la interfaz de revisión en Backoffice. El código exige instalar 69 y luego 71 para activar el flujo persistente en LAB. No se ejecutó SQL en LAB ni se generó APK.


Flutter, Analyze y contratos pasaron en [47918692806](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47918692806) sobre `4603df42f885a33043eefecd14af8e951a34b4e1`. El ensayo aislado de PostgreSQL 17.11 pasó con el contrato archivado de retos. Las huellas SHA-256 de instalación y reversión figuran en la propuesta 71. Quedan pendientes la comprobación física y las autorizaciones SQL. PF-11, PF-18 y PF-20 no avanzaron en este corte.

### Selector de mapa, fotos y revisión de estadios

PF-08 incorpora selección en mapa desde el formulario, foto opcional recodificada a PNG y revisión desde Backoffice V5.9. La propuesta 72 mantiene privadas las fotos pendientes y reserva decisiones a revisores habilitados. El ensayo de PostgreSQL 17.11 verificó rechazo de archivo inválido, acceso privado, aprobación, revocación, auditoría y conservación al revertir. La cadena 69 → 71 → 72 requiere autorizaciones específicas. Quedan pendientes validaciones físicas, aprovisionamiento autorizado de revisores y traslado al Backoffice web cuando se implemente. PF-06 y PF-07 conservan la propuesta 70 y sus pruebas previas. No se modificó LAB ni se generó APK.


El paso Flutter, Analyze y contratos aprobó en [47966621199](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47966621199) sobre `b9a35ed24e8b0c0061d93fafd130cf3e54c059d9`. También se repitió y aprobó el ensayo de consentimiento de la propuesta 70 en una segunda instancia PostgreSQL 17.11. El mapa, consentimiento y compartir requieren verificación física. PF-11, PF-18 y PF-20 no avanzaron en este corte.

### Encuentros externos y cadena de estadios

PF-18 añade preparación de alineación local vinculada al reto, código SWL compartible, solicitud por el rival y aprobación del organizador. El reto aprobado vuelve al flujo de aceptación del rival. El editor del encuentro recupera el borrador conservando precedencia de alineaciones ya guardadas y de borradores locales. Pasó el ensayo aislado en PostgreSQL 17.11 con el contrato archivado de retos y con la validación existente de plantillas. Pendiente de autorización SQL y prueba física. El inventario fija rutas, commits, huellas y seguridad de 69 → 71 → 72. PF-06 y PF-07 conservan sus pendientes operativos. La revisión de estadios debe pasar al Backoffice web definitivo. No se ejecutó SQL en LAB ni se generó APK.


Flutter, Analyze y contratos pasaron en [47968572095](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47968572095) sobre `0c02705c9a1c63cd19ce7171c8b5c097eae5c2d1`. PF-18 sigue pendiente de cotejo e instalación de la propuesta 73 y prueba física. PF-11, PF-20 y los bloques posteriores no se modificaron en este corte.

### PF-12 · Banner fijo compartido en Mánager y Pelotero

Se incorpora el banner compacto existente encima de la navegación de ambos hubs, fuera del contenido desplazable. Mánager deja de usar el carrusel de patrocinadores codificados; conserva el acceso a jugar y el banner usa campañas autorizadas del equipo activo. Pelotero usa el ámbito de sus equipos en el perfil. La pizarra de anotación no cambia y conserva su publicidad pasiva. Se añade una comprobación de presencia del banner en el ensayo del Pelotero y una salida segura cuando Supabase no está inicializado. Pendientes CI, validación física de tamaño, consentimiento, cambio de equipo y contacto. No se ejecutó SQL ni se solicitó compilación de APK.

### PF-17 · Protección de navegación horizontal

Se confirmó el PageView compartido de Mánager y Pelotero con conservación de páginas y bloqueo cuando se muestra el teclado. Fanático conserva su navegación por gesto, ahora también la deshabilita con teclado visible y comparte una función de transición acotada. Se añadió prueba de dirección, límites, velocidad y teclado. CI de este cambio y pruebas físicas pendientes. El paso Flutter, Analyze y contratos de PF-12 pasó en la ejecución 48120265920; el resto de esa ejecución estaba en curso al cotejar. No se ejecutó SQL ni se solicitó APK.

### PF-20 · Candidata de doble aprobación previa al partido

Propuesta 74 parcial: guardia de cancelación unilateral de retos aceptados sin partido, solicitud y respuesta con revisión, bloqueo de preparación mientras se decide y auditoría privada. No es autorizable todavía: faltan cotejo de contratos LAB, ensayo aislado, integración Flutter, avisos y reversión. No se ejecutó SQL ni se solicitó APK.

### PF-20 · Integración de Agenda con candidata 74

Se encontró una interfaz previa que llamaba a swl_pf20_challenge_cancel con identificador de solicitud, incompatible con la candidata 74. Se armonizó la RPC, revisión y estados, con comprobación de respuesta y protección adicional para CANCEL histórico de reto aceptado. No se instala la propuesta ni se habilita una ruta alternativa cuando falta. Pendientes avisos, ensayo PostgreSQL, reversión, CI y prueba física. No se ejecutó SQL ni se solicitó APK.

### PF-20 · Ensayo aislado y reversión candidata

Se añadió ensayo con PostgreSQL 17.11 desechable, workflow sin credenciales LAB y reversión que conserva auditoría y rechaza solicitudes pendientes. CI pendiente; aún faltan pruebas con conexiones independientes, avisos y cotejo LAB. Propuesta 74 no autorizable todavía. No se ejecutó SQL remoto ni se solicitó APK.

### Regresión Agenda Fanático y evidencia PF-20

El ensayo aislado 48330235197 de propuesta 74 pasó. La regresión general 48330234870 registró 314 pruebas Flutter aprobadas y dos fallos de orden de favoritos en 360 y 1024 dp. El fixture anterior usaba swl.favorites.null sin sesión, incompatible con el aislamiento por cuenta. Se corrige el fixture mediante sesión sintética y favoritos de esa cuenta, añadiendo claves ajenas y anónimas que no deben influir en el orden esperado. No se relaja la protección de producción. Reejecución pendiente. No se instaló SQL ni se solicitó APK.

### PF-20 · Concurrencia y contrato de cuenta

La ejecución 48335707510 superó Flutter, pero falló un contrato Python que esperaba una guardia antigua sin cuenta. Se actualiza esa aserción para exigir equipo y cuenta y delimitar el método. El ensayo 74 ahora incluye dos conexiones independientes en competencia por solicitud y por respuesta aceptar/rechazar, verificando una sola decisión y auditoría. Resultados de esta ampliación pendientes. No se ejecutó SQL LAB ni se solicitó APK.

### PF-20 · Evidencia de concurrencia y candidata de avisos

Los workflows 48340324634 (PostgreSQL aislado) y 48340324469 (regresión general) finalizaron con éxito sobre d231062. Se publica un complemento candidato de avisos de solicitud y rechazo que reutiliza v59_notice_emit y no emite un segundo aviso de aceptación. Pendientes ensayo con motor de avisos real, invalidación de solicitudes resueltas, cotejo del contrato LAB y reversión conjunta. No se ejecutó SQL LAB ni se solicitó APK.

### PF-20 · Vigencia de solicitudes de cancelación

El complemento invalida avisos de solicitud al aceptar o rechazar la revisión, conservando el historial. Se amplía el ensayo aislado con el emisor y trigger archivados de la propuesta 59, verificando destinos, invalidación y ausencia de confirmaciones duplicadas. Pendiente resultado CI, cotejo LAB y transporte FCM. No se ejecutó SQL LAB ni se solicitó APK.

### PF-20 · Avisos y corrección de acciones Flutter

CI general 48350530565 y ensayo aislado 48350530499 del commit 5b3d096 aprobados, incluidos avisos con emisor archivado e invalidación. Revisión adicional detectó dos etiquetas de acción intercambiadas en Flutter: aprobar rival externo debe enviar approve y aceptar cancelación conjunta debe enviar accept. Se corrigen ambas y se añade contrato de regresión específico. Validación del nuevo commit pendiente. FCM físico, cotejo LAB y autorización siguen pendientes. No se ejecutó SQL LAB ni se solicitó APK.

### PF-11 · Revalidación de fichas públicas al retornar a la aplicación

CI general 48352260799 aprobada. Se protege la ficha pública también al suspender Android: oculta identidad e historial, descarta respuestas anteriores a la suspensión y revalida al regresar. Se añade prueba widget de revocación periódica, restauración autorizada y regreso con permiso revocado. CI pendiente. No cambia la proyección SQL ni se instala SQL. Validación física independiente pendiente.

### PF-11 · Ajuste del ensayo de ciclo de vida

CI 48354223947: 316 pruebas Flutter pasaron y una falló al esperar un nuevo frame después de entrar directamente en paused. Se ajusta el ensayo a la secuencia de estados de Android y se comprueba ocultación en inactive, cuando los frames siguen habilitados, y revocación al volver a resumed. No se relaja la protección del código. Causa propuesta pendiente de confirmar con nueva CI. No se ejecutó SQL ni se solicitó APK.

### PF-03 · Fecha deportiva y fecha de registro

CI 48356014733 aprobada: 317 Flutter, 90 contratos Python, 69 observaciones Analyze no bloqueantes. Agenda y Pizarra del Mánager distinguen fecha programada de fecha de registro y ausencia de fecha. Se conserva el orden cronológico existente; no se inventa fecha real de juego para históricos. Pendiente fuente verificable de inicio real y prueba del nuevo commit. No SQL ni APK solicitadas.

### PF-10 · Sonido y vibración desde preferencias

CI 48368697893 aprobada para PF-03. Se centraliza el canal Android existente y se configura el sonido de notificación del sistema para nuevas instalaciones, sin crear un canal nuevo ni intentar sobrescribir las preferencias del usuario. Centro de notificaciones ofrece acceso directo a los ajustes Android del canal, con fallback de ajustes de aplicación para versiones antiguas. Se amplía prueba widget. Validación CI y física del sonido pendientes; despacho inmediato no medido. No SQL ni APK solicitadas.

### PF-10 · Instrumentación de latencia del despachador

Candidata versionada: métricas agregadas de tick, OAuth, claim, ventana de autorización y FCM, duración total y resultado de la ejecución. No se registran tokens, recibos ni cuentas. Se conserva respuesta HTTP, cron, límites y reglas de envío. Ensayo simulado ampliado; pendiente ejecución y despliegue autorizado. No mide todavía espera previa al cron ni recepción física Android. No se ejecutó SQL ni se solicitó APK.

### PF-19 · Contrato inicial de autorización del portal

Candidata 75 de RPC separadas por permiso, AAL2, sesión vigente y auditoría de mutaciones. Se conserva el Backoffice móvil y las rutas antiguas hasta el corte probado; no se declara MFA global mientras sigan disponibles. Dependencia 72, ensayo, interfaz web y reversión pendientes. CI general y medición simulada del commit d0fcef0 aprobadas. No SQL ni APK solicitadas.

### PF-19 · Ensayo aislado de autorización

CI general 48375465793 aprobada. Se añade workflow PostgreSQL 17.11 desechable y prueba de AAL, sesión, roles separados, revisión de campaña, auditoría y reversión sin perder registros. El backend de estadios y Auth son fixtures; las campañas usan contrato archivado. Pendientes CI, portal y protección de rutas heredadas. No SQL ni APK solicitadas.

### PF-19 · Corrección del primer ensayo

El ensayo 48377963357 falló al compilar la condición PL/pgSQL CASE de la guardia de autorización. Se añade paréntesis explícito alrededor de CASE sin modificar permisos ni reglas. Nueva ejecución pendiente. No SQL LAB ni APK solicitadas.

### PF-19 · Portal web inicial

Se añade interfaz web independiente con cliente inyectado, MFA TOTP de factor previamente inscrito, consulta de capacidades del servidor y módulos de lectura separados. Sin despliegue; falta integración del SDK, inscripción MFA, edición y revisión, pruebas reales y protección de rutas antiguas. Ensayo SQL 48378264685 aprobado. No SQL LAB ni APK.

### PF-19 · Contrato cliente de edición de campañas

CI portal 48385619110 y general 48385618752 aprobadas. Se implementa guardado de campaña en capa cliente con revalidación de permisos por operación, validación HTTPS, contacto WhatsApp sin web obligatoria, fechas, revisión optimista y rechazo de respuesta obsoleta. Pruebas sintéticas ampliadas. Falta formulario web, SDK real y corte de seguridad de rutas antiguas. No SQL LAB ni APK.

### PF-19 · Formulario web de campañas

CI portal 48386356836 aprobada. Formulario de alta y edición conectado a la capa de acceso, WhatsApp sin web obligatoria, vigencia en hora dominicana, revisión y ámbito de equipo conservados, bloqueo de guardado repetido y reconsulta ante fallo. Prueba de conversión horaria añadida. Pendientes nueva CI, pruebas navegador/SDK real y revisión de estadios. No SQL LAB ni APK.

### PF-19 · Revisión web de estadios

CI 48386681374 general y 48386681422 portal aprobadas para formulario de campañas. Se incorpora consulta de fotografía con RPC AAL2 y permiso de estadios, aprobación tras carga válida en navegador y opción mantener privado, confirmación y reconsulta. Se amplían ensayos sintéticos JS y PostgreSQL y reversión. Pendientes CI, foto real, SDK, pruebas navegador y protección de caminos heredados; no se declara completado PF-19. No SQL LAB ni APK.

### PF-19 · Corrección de delimitadores y foto no decodificable

CI 48401753477 y 48401753691 aprobadas; ensayo 48401753527 falló por delimitador de cuerpo SQL de un solo dólar, detectado también en candidata. Se usan delimitadores etiquetados en ambos archivos y se refuerza el bloqueo de aprobación ante error de decodificación de la imagen. Nueva CI pendiente. No SQL LAB, despliegue ni APK.

### PF-19 · Identidad oficial del portal

Se reutiliza exactamente el blob del icono oficial Android 48b99883500ce55798407aa7484a47c3607f433e como backoffice/logo.png, sin modificar el archivo original ni crear un diseño nuevo. CI 48405427595, 48405427572 y 48405427632 aprobadas. Pendiente integración SDK real, rutas heredadas y navegador. No SQL LAB, APK ni despliegue.

### PF-19 · Inicialización restringida a LAB

CI 48425260231 y 48425260223 aprobadas. Se incorpora arranque web con validación de URL LAB exacta y clave publicable, sesión no persistente y bloqueo ante configuración/SDK ausente. Pruebas sintéticas de rechazo de otras URLs y claves privadas. Pendiente empaquetar SDK real con lockfile, configuración de despliegue, MFA real y rutas antiguas. No SQL ni APK ni despliegue.

### PF-19 · Empaquetado local del portal

CI 48450088255 y 48450088278 aprobadas. Se añade empaquetador local con lista cerrada de archivos, logo original, clave exclusivamente publicable y URL LAB fija. Requiere bundle SDK previamente revisado; no instala dependencias ni despliega automáticamente. Se excluyen configuración y salida generada del control de versiones. Pendiente obtener SDK fijado con lockfile, probar bundle real y cerrar rutas antiguas. No SQL LAB ni APK.

### PF-19 · Sesión administrativa y ensayo de dependencias del 10 de diciembre

Sobre `80938fc3d7426a4954c1061e2e025d61e573ee46`, Flutter oculta el contenido administrativo y sus diálogos ante salida, cambio de sesión o pérdida de permisos. Web invalida respuestas anteriores a cambios de sesión, limpia los formularios y revisa periódicamente los permisos del contenido visible. Las RPC aplican autorización en servidor en cada operación. El ensayo PostgreSQL 17.11 carga la cadena real 69 → 71 → 72 y el código archivado de campañas. Verifica AAL y sesiones con claims sintéticos, rechazo de rutas heredadas, fotos privadas y aprobadas, auditoría, conservación y restitución de permisos en reversión. Se corrigió el Base64 con saltos de línea de las fotografías. Pasaron tres suites web y 90 contratos Python. Se empaquetó localmente el portal con el SDK JS y una clave publicable de prueba.

Quedan pendientes las pruebas con Auth real y dispositivos, la verificación del catálogo de LAB y la instalación autorizada. El portal actual cubre campañas y revisión de estadios. La cobertura administrativa restante sigue abierta en la matriz. Este corte no instala SQL, despliega el portal ni genera APK.
