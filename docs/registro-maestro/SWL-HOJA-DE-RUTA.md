# Hoja de ruta de Softball World Lineup

## Publicación pública de V5.9 · enero de 2027

**Plataformas.** Android y Google Play tienen prioridad para el lanzamiento público de enero de 2027. El trabajo de iOS se retoma después del lanzamiento. El arquitecto evaluará entonces si conviene acelerar la salida para iPhone, según el avance de la app.

Decisión del 22 de diciembre de 2026. La prioridad es cerrar y publicar SWL V5.9 en enero de 2027. Torneos y Copas siguen aprobados para Competencias SWL. Si al cierre de diciembre todavía requieren desarrollo o validaciones, pasan a una actualización posterior y la publicación de enero sigue con el alcance validado.

Los rankings de peloteros y los contenidos de inicio ya acordados para Pelotero, Fanático y Mánager forman parte del alcance de enero. El ranking general debe estar disponible en los tres inicios sin depender de Torneos y Copas. Los rankings específicos de competencia se entregan con su módulo.

El primer corte del ranking general muestra los líderes anuales en hits y sus jonrones en los tres inicios. Flutter y PostgreSQL aislado pasaron sus validaciones. La función de consulta está instalada y verificada con datos oficiales en LAB. Queda el recorrido Android con los tres roles en el corte consolidado. [Evidencia del ranking](../../propuestas_lab/ranking_general_v59/README.md)

El cierre da prioridad al flujo de partidos, la anotación y sincronización en vivo, los permisos por rol, Agenda, Fanático, estadísticas y Box Score. La entrega pública requiere verificar el corte consolidado y preparar su publicación en Google Play. Para 106-N, el ensayo aislado está aprobado y la instalación en LAB queda sujeta a preparar sus dependencias y al permiso correspondiente.

### APK LAB V5.9.0+11

Corte `fc323e8b0de8f0a4944a4b38de2ae90de15c0858`. Incluye ranking general y apelaciones del motor 103 a 106-N. GitHub Actions aprobó 496 pruebas Flutter, 92 contratos Python, la firma LAB, el arranque limpio y la actualización 10 → 11 en emulador Android. SHA-256 de app-release.apk `9883635a8ab044c9a6dc34ac2b4920df7c9611716e35596edd69ce8228c1c101`. Queda el recorrido en dispositivo de los tres roles y una apelación con Deshacer en un partido de prueba.

[APK LAB](https://github.com/cuevas5406/softball-world-lineup/actions/runs/51233700558/artifacts/17621008352) · [ZIP de fuentes](https://github.com/cuevas5406/softball-world-lineup/actions/runs/51233700558/artifacts/17621751176) · [Evidencia](https://github.com/cuevas5406/softball-world-lineup/actions/runs/51233700558)

### Clasificación de efectividad

La EFE del ranking debe usar el mismo criterio que el Box Score de SWL. Se calcula con 18 × carreras limpias / outs acreditados y se ordena de menor a mayor antes de redondear. Los totales requieren cobertura completa de outs y carreras limpias de los partidos oficiales del período. Cero limpias con evidencia completa es un dato válido. Si las carreras limpias son indeterminadas, se conserva el estado de evidencia incompleta y el lanzador no se clasifica.

Flutter ya reconstruye ese crédito para el Box Score, incluida la evidencia de apelaciones. Para el ranking queda construir una fuente que reproduzca esos créditos para todos los lanzadores elegibles antes de ordenar, y definir el requisito de entradas lanzadas. [Evidencia del motor de pitcheo](SWL-EVIDENCIA-PITCHEO-0019.md)

### APK LAB V5.9.0+12 · 25 de diciembre de 2026

Corte `8840a2a016295c6da0cfde20af69ade6f9c97b6b`. Consolida carrusel de Fanático, trofeo en los tres roles, líder nacional, categorías Hits, HR, CI y AVE, filtro provincial de AVE y cromito con puesto compartible. GitHub Actions aprobó 497 pruebas Flutter, 92 contratos Python, firma LAB, arranque limpio y actualización 11 → 12 en emulador. SHA-256 de app-release.apk `246f7984f1416f5dd8cd004a6339200c3f1566d1cb080f438d7bca10a679fabf`. Queda el recorrido en dispositivo. La clasificación EFE sigue pendiente.

[APK LAB](https://github.com/cuevas5406/softball-world-lineup/actions/runs/51798700305/artifacts/17854291288) · [ZIP de fuentes](https://github.com/cuevas5406/softball-world-lineup/actions/runs/51798700305/artifacts/17854335012) · [Evidencia](https://github.com/cuevas5406/softball-world-lineup/actions/runs/51798700305)

### APK LAB V5.9.0+13 · 27 de diciembre de 2026

Corte para la última prueba en el teléfono de Los Jodones y la tablet de Los 300. Commit `9e89cab4490760cab69486cb9ecc3d68ac383999`. Incluye el selector Provincia → Municipio y el ajuste que conserva el banner mientras carga la siguiente imagen. El ranking de bateo sigue disponible en los tres roles. La sección móvil de Premios y la captura documental siguen desactivadas en este corte.

GitHub Actions aprobó 502 pruebas Flutter, una verificación adicional con defensa desactivada y 92 contratos Python. El analizador registró 84 avisos o informaciones no bloqueantes. La APK usa la firma permanente LAB, declara API objetivo 36 y pasó arranque limpio y actualización 12 → 13 en emulador. Tamaño de `app-release.apk`: 73.532.709 bytes. SHA-256 `1bc2ad882bb6046ce09bd5624e12894ecd0ae881572016b4dfedebef03834e50`. Descarga independiente del ZIP de APK, fuentes y evidencia verificada, incluidas las huellas y el commit del archivo de fuentes.

Falta validar en dispositivos la sincronización, el doble play 3–4–3, fly con tiro, Deshacer, Box Score y los recorridos por rol del [guion de prueba](SWL-V59-PLAY-PRUEBA-CERRADA.md). Después corresponde generar y verificar el AAB oficial para Play Console.

[APK LAB](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52154815865/artifacts/17993509244) · [ZIP de fuentes](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52154815865/artifacts/17994360852) · [Evidencia Android](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52154815865/artifacts/17994252333)

### Preparación de Google Play

La configuración de Android incluye un modo de firma oficial explícito y separado de LAB. La compilación oficial falla si se pide la firma y falta su almacén, o si el entorno mezcla el almacén LAB con el modo oficial. Queda verificar el certificado de carga y generar el AAB contra la configuración oficial cuando se autorice ese corte.

Antes de enviar a revisión, confirmar el acceso a producción en Play Console, el formulario de seguridad de datos, el flujo de solicitud de eliminación de cuenta dentro de la app y su enlace web. Estado de la cuenta y las URLs públicas pendientes de confirmación. [Eliminación de cuentas](https://support.google.com/googleplay/android-developer/answer/13327111) · [Pruebas cerradas de cuentas personales nuevas](https://support.google.com/googleplay/android-developer/answer/14151465)

## Completado

- V5.6 consolidó alineaciones, pizarra sincronizada y cierres reglamentarios.
- V5.7 cerró el bloque de anotación en vivo, elegibilidad, sustituciones, cambio de pitcher, cancelación conjunta, Fanático y Box Score separado.
- V5.8 incorporó perfiles y acumulados en Flutter. El COMMIT de LAB de roles y vinculación por código superó los controles de 29 tablas. [Registro de instalación](SWL-ESTADO-ACTUAL.md#registro-de-instalaciones-y-evidencia)

- En Flutter se implementó el rediseño Pelotero y la tarjeta deportiva. [Pantallas y datos](SWL-MODULO-PELOTERO.md)

## Prioridad inmediata de V5.8

| Orden | Trabajo | Criterio de cierre |
| --- | --- | --- |
| 1 | Validación física del pitcheo acumulado | Contrastar el perfil con la [evidencia por partido de SWL-0019](SWL-EVIDENCIA-PITCHEO-0019.md). Revisar mínimo histórico de 16.0 IP, filtros y guiones de ERA y WHIP cuando falten datos. |
| 2 | Validación física del módulo Pelotero | Recorrer Inicio, Estadísticas, Agenda, Equipos y Perfil en teléfono y tablet. Revisar logos, historial, Box Score, foto y filtros sin perder la sesión. |
| 3 | WhatsApp en dispositivo | Compartir la tarjeta deportiva del período y equipo seleccionado. Comprobar el PNG recibido y el Box Score oficial compartido. |
| 4 | Pruebas físicas consolidadas | Cerrar la matriz en el teléfono de Los Jodones y la tablet de Los 300 con versión, commit, juego, hora, resultado y evidencia. El propietario realiza la compilación por GitHub Actions. |

## Matriz física pendiente

| Escenario | Resultado esperado |
| --- | --- |
| Cambiar entre Mánager, Pelotero y Fanático | Misma sesión, ficha vinculada visible y permisos correctos por equipo. |
| Canjear código autorizado y volver a intentar | Se conserva el código público y la ficha original. Un segundo canje o un destinatario distinto no adquieren la identidad. Usar un fixture o una ficha de prueba autorizada. |
| Nombramiento temporal, vencimiento y recuperación | Límite de dos, permiso activo mientras corresponda y recuperación por el titular después del vencimiento. |
| Transferencia, renuncia o revocación con encuentro abierto | El saliente pierde solo la administración afectada, el sucesor recibe el control, ambos dispositivos refrescan los permisos y el sucesor puede continuar la anotación con el marcador y el historial previos. |
| Estadísticas y exportación | SWL-0019 coincide con la evidencia oficial de pitcheo. Validar filtros, Box Score, tarjeta y archivo recibido por WhatsApp. |
| Regresión deportiva | Contrastar DP/deshacer, cierre automático en el umbral reportado de 3.ª baja 16–1, extras con corredor en segunda y pizarra Fanático en vivo. Usar encuentros de prueba sin modificar juegos históricos. |

## Evolución aprobada después de V5.8

- **Competencias SWL dentro de Agenda.** Torneos y Copas con calendarios persistentes e invitaciones por código SWL. Los torneos suelen durar más y convocar a más equipos. Las copas suelen reunir pocos equipos y jugarse en un día, con formatos flexibles. Incluir liga, grupos y eliminación, posiciones, desempates configurables, historial y rankings por competencia.
- **Rankings, rivalidades y estadísticas acumuladas.** Reutilizar identidades, juegos oficiales, representación histórica y filtros. Los identificadores de competencia deben persistir para asociar juegos y estadísticas sin duplicarlas.
- **Comunidad, promociones, publicidad y Backoffice.** Módulos aprobados para definición posterior de alcance, permisos y datos.
- **Preparación del lanzamiento.** Pruebas en diciembre y publicación prevista a partir de enero, sujeta a cierre de validaciones y preparación de Google Play. Cualquier limpieza de datos de prueba requiere autorización explícita y debe preservar los datos oficiales.

Para retomar en otra conversación, leer primero el [estado actual](SWL-ESTADO-ACTUAL.md) y las [reglas y decisiones](SWL-REGLAS-Y-DECISIONES.md). Verificar la punta de la rama y registrar el nuevo resultado aquí al cerrar cada bloque.

## Puerta de entrada a las pruebas generales

La última corrección se validó en Android según confirmó el propietario. Para el corte de estabilización queda autorizar por separado la propuesta de Agenda, contrastar confirmados reales con los tres roles y registrar la recepción del PNG/PDF en WhatsApp. [Casos y evidencia disponibles](SWL-ESTABILIZACION-V58.md).

## Validación de Agenda y publicidad

- Contrastar en Android confirmados de LAB, con y sin partido preparado, mediante los tres roles.
- Revisar el espacio publicitario en teléfono y tablet bajo Jugadas. Confirmar que los controles deportivos y sus gestos conservan su área y que Agenda, Alineaciones y Box Score continúan operables.
- Probar el consentimiento en un dispositivo de prueba y observar AdMob únicamente en lectura oficial. La activación comercial y Backoffice permanecen como entregas posteriores.

## V5.9 en desarrollo

La rama `pruebas-de-V5.9` continúa desde `c8d205d`. [Auditoría, cambios y pendientes de V5.9](SWL-V59-AUDITORIA.md).

### Mandato de cierre V5.9 · 28 de diciembre de 2026

Fecha objetivo: 30 de diciembre de 2026. Por decisión del arquitecto, la reconstrucción de CI y carreras limpias de partidos históricos de LAB no es un requisito de lanzamiento: esos datos se utilizaron para pruebas. Conservar el desarrollo de recuperación, pero no dedicar recursos a completarlo para este corte. Validar la cadena de anotación de partidos nuevos, estadísticas y premiación con resultados controlados; diferenciar datos pendientes de ceros reales. El entorno oficial debe iniciar sin datos deportivos de prueba; no se autoriza eliminar datos de LAB ni ejecutar SQL con esta decisión.

- Bateadores: mantener Hits, Jonrones, Impulsadas y Promedio (AVE); cada categoría conserva 25 % en el MVP de bateo según el criterio aprobado. El MVP es un reconocimiento adicional, no sustituye los cuatro rankings.
- Backoffice: commit `f7f9001b7443cd94fd990c12b0825714fd0aac2a`; las cuatro categorías mensuales comparten patrocinio opcional independiente, foto mediante el perfil autorizado o iniciales, orden de la estadística seleccionada y exportación PNG. Se mantiene el MVP del mes/año y sus Top 5. Sin cambios en el cálculo ni en SQL.
- Evidencia: [tarjetas sociales en navegador con sesión simulada y datos sintéticos](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52320379880) y [pruebas del portal](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52320379913), ambas aprobadas. Matriz: cuatro categorías por tres ámbitos territoriales, cuatro modalidades de MVP, patrocinio, fotos, nulos y descarga. Falta desplegar la vista LAB autorizada y comprobar los resultados con partidos nuevos.
- Pitchers: siguiente bloque, utilizando ERA, WHIP, carreras limpias, ponches e IP según reglas aprobadas y sin reconstrucción histórica obligatoria. Top 100: mantener lo implementado si es estable; aplazar activación si compromete el cierre. No iniciar V6.0.
- La compilación automática [52320379854](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52320379854) se canceló, sin artefactos, para preservar una única entrega consolidada.

**Vista previa autorizada y desplegada (28 de diciembre):** [bateadores-f7f9001](https://bateadores-f7f9001.swl-backoffice-lab.pages.dev/) · deployment `7e952c6a-2aeb-4d5c-b80d-bb12e78b7c28`. Fuente exacta `4aa1542163924ab3d9dd64e51a0b58ed21e4a4d3` (código de tarjetas `f7f9001b7443cd94fd990c12b0825714fd0aac2a`), 11 recursos, SHA-256 ZIP `17b130eb1e7bd86bc5c06964785656f2dd98e5da7cfe35f9a344908e136eee77`. Se reutilizó el SDK aprobado y la configuración publicable de LAB del respaldo PF97-02; el portal cargó «Inicia sesión». Se verificó que el despliegue principal `c0db7bb1-0a34-4e82-ac25-1d280e4b4b26` sigue intacto. Pendiente comprobación funcional con una sesión LAB de operador y datos nuevos; no se ejecutó SQL ni se generó APK.

**Validación visual en teléfono por el arquitecto (vista previa bateadores-f7f9001):** las cinco selecciones respondieron usando la sesión LAB. Hits (9, 8, 7, 7, 6), Jonrones (6, 5, 4, 4, 3), Impulsadas (4, 3, 2, 1, 1) y AVE (0.667, 0.471, 0.455, 0.450, 0.389) muestran el orden esperado de los resultados devueltos para noviembre de 2026, ámbito nacional, incluyendo empates. El MVP de bateo muestra «Liderato provisional. El ganador oficial sigue pendiente». Se comprobó la generación visual de tarjetas/texto para redes y una imagen independiente del patrocinador en AVE; los datos faltantes se representan con guion, y los ceros registrados se muestran como 0. Esta evidencia confirma presentación y comportamiento del Backoffice con datos LAB existentes; no certifica la reconstrucción histórica, el cálculo desde jugadas nuevas ni el ganador oficial. El siguiente bloque es pitchers. Mantener pendientes las pruebas integrales de partidos nuevos y la entrega final consolidada.


**Cierre de validación automatizada del bloque de premios (28 de diciembre):** fuente `b15e4ab9ece3d104ffc007fc54cb98b120d41463`. Se conservaron todas las categorías de bateo. Flutter y Backoffice exponen EFE, WHIP, CL, K e IP derivados de outs en pitcheo (17 outs = 5.2 IP). [Pruebas consolidadas](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52366317686): 505 pruebas Flutter aprobadas, prueba adicional defensiva desactivada aprobada y 9 pruebas Node de puntaje, créditos y proyección/publicación sintética aprobadas. El análisis estático no tiene errores, pero registra 2 advertencias y 82 informes informativos (no fatales). [Tarjetas sociales](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52366317549): aprobadas en Chromium con sesión simulada, incluyendo los cinco parámetros de pitcheo, 0 CL, dato ausente y empates; se preserva la prohibición de exportar un ganador provisional. [Trabajo APK](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52366317633): omitido íntegramente por marca `[tests-only]`, sin compilación ni firma. No se ejecutó SQL ni se alteró LAB/producción. No se publicaron ganadores oficiales ni se aprobaron nuevas ponderaciones. Pendiente: validación integrada con partidos nuevos anotados en LAB y autorización independiente de entrega/despliegue; no reconstruir datos históricos como condición de lanzamiento.


**Comparación interna de pitcheo (28 de diciembre):** `3e279fd93bd88b6596b033a1b2b23882104ec5b8`. Se añadió el adaptador de comparación a la misma agregación y lectura paginada que alimentan el publicador, incluyendo lanzadores no elegibles, créditos incompletos y cobertura pendiente. [Recorrido Box Score/puntaje](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52370717740) y [regresión consolidada](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52370717746) aprobados. [Trabajo APK](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52370717942) omitido. No se ejecutó SQL, no se desplegó servidor ni se publicó un ganador. La comparación administrativa todavía requiere conectar el adaptador a una fuente autorizada y resolver nombres en servidor; la RPC existente no aporta CL/EFE. No afirmar disponibilidad en LAB hasta verificar esa conexión.


**Cotejo de catálogo LAB autorizado (28 de diciembre):** exclusivamente metadatos `pg_proc`, `pg_class`, `pg_attribute`. Confirmadas 16 funciones relevantes, incluidas `swl_v59_award_standings`, `swl_v59_national_top_100`, `swl_v59_backoffice_award_comparison` y las privadas `v59_award_pitching_page` y `v59_publish_award`. Las tres tablas de premios tienen RLS y ACL exclusiva de postgres; los lectores públicos de premios no conceden ejecución a anon; fuente y publicador no conceden ejecución a ningún rol API. La comparación instalada usa `game_pitching` (outs, H, BB, K; sin CL/EFE). Se confirma que falta ejecutar el proceso interno autorizado para producir la revisión provisional, no reinstalar las funciones existentes. No se leyeron datos de partidos/jugadores, no hubo cambios SQL. En Backoffice se prepara el uso de las posiciones de la misma revisión provisional de pitching, sin combinar por nombre con créditos viejos, conservando bloqueo de ganadores oficiales. Si no existe revisión, queda la comparación básica explícitamente incompleta. El adaptador interno para todos los lanzadores sigue pendiente de conexión operativa. No se aprueban ponderaciones ni publicación por este cambio.

**Resultado del ajuste de Backoffice** `1dbcb13b4a2ed493017b925a2717abdca2ad242a`: [tarjetas y comparación de la revisión provisional](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52372097951) y [portal](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52372097934) aprobados, [APK](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52372097985) omitida. Sin despliegue ni escritura de SQL. Primer cálculo/publicación provisional real y comparación de no clasificados pendientes. El proceso interno necesita una sesión administrativa AAL2 vigente y autorización independiente; no reutilizar credenciales de PF-06 ni simular una sesión.


**Candidato de piloto de pitchers (28 de diciembre):** preparado `piloto_actor/` con puentes privados y actor NOLOGIN independiente de PF-06, restringido a fuente paginada y publicación nacional PITCHING PROVISIONAL; MFA y reglas originales conservadas. `piloto_psql.mjs` exige TLS verify-full, LAB, rol piloto, sesión Auth AAL2 verificada y transacción repetible; por defecto solo lectura y ROLLBACK, resumen sin jugadores. Se aprobaron 7 pruebas Node sintéticas del comparador y piloto; pendiente ensayo SQL aislado, instalación/autorización del actor y validación real. Sin SQL ejecutado, APK ni despliegue. No se registraron reglas ni ganadores. El comparador de todos los lanzadores aún no se publica en el Backoffice.

**Ensayo del actor privado autorizado y aprobado (28 diciembre):** [GitHub Actions 52374696962](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52374696962), job 161999604978. Fuente exacta `d7392c7fc78da7f1f412b068b0c55e7635233fa4`. PostgreSQL 17.11 aislado `swl_awards_pilot_isolated`, sin credenciales LAB ni producción. SHA-256 instalación `53496f23c228272f32c29cf7a27e1b80208f0fb1c9c5530fe17f7bfafa898dfd`, reversión `d5a0d50a06542f6172b6a51a6b5796fe7369786c68a208c0ef82ae8f6e0bc92f`, ensayo `6584231534216ad1ba7b141e56b5c18db77b65cf0636e1a0585afa2c9495ee5a`. COMMIT de instalación y reversión, ROLLBACK de publicación sintética; NOLOGIN, ACL sin roles API ni acceso directo a funciones subyacentes, bloqueo sin MFA simulado, ámbito provisional nacional, preservación del publicador previo. Resultado `SWL_AWARDS_PILOT_ISOLATED_OK`. [APK omitida](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52374697237). No equivale a validar una sesión AAL2 real o publicar resultados reales. Pendiente autorización separada de instalación exclusivamente NOLOGIN de LAB y activación temporal posterior.

**Instalación LAB NOLOGIN autorizada y confirmada (28 diciembre):** proyecto `wgeziptdoabyicufnrfk`, PostgreSQL 17.11, fuente `d7392c7fc78da7f1f412b068b0c55e7635233fa4` y SHA-256 exacto instalación `53496f23c228272f32c29cf7a27e1b80208f0fb1c9c5530fe17f7bfafa898dfd`. Primer intento ROLLBACK por comprobación adicional que rechazaba la membresía de administración automática de PostgreSQL administrado; cotejo independiente confirmó ausencia de actor y puentes. Segundo intento con la misma instalación y comprobación ajustada: COMMIT `SWL_AWARDS_PILOT_INSTALLED_NOLOGIN`. Solo se admitió la membresía administrativa inherente de postgres (ADMIN=true, INHERIT=false, SET=false). Verificado después del COMMIT: actor sin LOGIN, herencia, superusuario ni bypass RLS; dos puentes privados ejecutables únicamente por actor (entre los roles evaluados); anon/authenticated/service_role rechazados y sin permisos directos del actor a funciones subyacentes o tablas de premios. Las tres definiciones preexistentes cotejadas preservaron su MD5. No se activaron credenciales, registraron reglas, leyeron partidos ni publicaron premios. No APK ni producción. Pendiente autorización separada para activar credencial temporal y prueba real con sesión AAL2 auténtica.

**Autorización integral del piloto provisional (28 diciembre):** el arquitecto autorizó activar temporalmente, calcular, publicar PROVISIONAL en LAB, verificar y devolver el actor a NOLOGIN, sin volver a pedir permisos parciales. Se registró con COMMIT la regla candidata `PITCHING / pitching-v59-candidate-35-30-20-15-r1 / official_approved=false` (EFE 35%, WHIP 30%, K/IP 20%, IP 15%; mínimo candidato 3 apariciones y 27 outs), sin aprobar ganador oficial. El registro estaba vacío para PITCHING antes del cambio. Los portales LAB y vista previa accesibles mostraron inicio de sesión; no se dispone de JWT AAL2 real y seguro para el corredor. No se activó LOGIN ni se creó contraseña, no se fabricaron claims ni se reutilizaron credenciales de documentos, no se leyeron partidas ni se publicaron resultados. Mantener autorización integral vigente para este piloto LAB; bloqueo técnico: sesión real y entrega segura de autorización al corredor. No pedir contraseña, JWT o códigos en chat.

**Sesión real AAL2 y contraste administrativo LAB (28 diciembre):** el arquitecto completó autenticación real; el portal fijo mostró «Acceso autorizado» y el módulo Contenido para redes permitió consultar Pitcher destacado, diciembre de 2026, Nacional. Mostró «Todavía no hay un ganador oficial para esta selección» y cuatro filas de prueba con J/outs de 2/8, 1/10, 1/1 y 2/23 respectivamente. Ninguna de las cuatro cumple el mínimo candidato de 3 apariciones y 27 outs según esta comparación básica; no se deduce la elegibilidad definitiva sin la proyección oficial. El portal fijo aún muestra columnas prerevisión (sin ERA/CL/IP/WHIP), confirmando que no se desplegó el cambio reciente. No se extrajo JWT, ni se publicó un resultado, ni se activó LOGIN. Sesión de navegador válida; falta conexión segura del proceso interno con esa autorización real (no simular claims ni extraer tokens). No dedicar recursos a reconstruir históricos; validar en partidos nuevos.

**Vista previa Backoffice de pitchers publicada y verificada (28 de diciembre):** proyecto existente `swl-backoffice-lab`, exclusivamente entorno Preview `pitchers-1dbcb13`; [vista previa](https://pitchers-1dbcb13.swl-backoffice-lab.pages.dev/). Código Backoffice `1dbcb13b4a2ed493017b925a2717abdca2ad242a`, ZIP reproducido desde `f598571d0ad368a1448f0ad4a1f6f0be42de070e` con SDK y logo aprobados; SHA-256 `86191383229830b245550b0bbf9b6856469b553e26fd703832a94d67f72ed7cc`. Cloudflare confirmó 11/11 archivos y Success; se verificó arranque hasta pantalla de inicio de sesión. No se modificó alias fijo LAB ni producción. Adicionalmente commit `7fb2a9a984bb89b7c2c015e10db899d9370f6645` prueba sintética de período sin clasificados: cuatro candidatos por debajo de corte, cero clasificados y sin escritura. Aún pendiente autenticación de la nueva vista previa y enlace seguro de la sesión AAL2 con el actor de cálculo/publicación provisional; ningún ganador publicado, actor NOLOGIN sin modificación en esta operación. Sin SQL ni APK.

**Validación real de la vista previa pitchers-1dbcb13 (28 de diciembre):** inicio de sesión y MFA confirmados por operador, estado Acceso autorizado, módulo Contenido para redes. Nacional/diciembre 2026/Pitcher destacado: sin ganador oficial; comparación básica real 4 lanzadores: 2 J/8 outs, 1 J/10 outs, 1 J/1 out, 2 J/23 outs; WHIP 6.75, 1.50, 9.00 y 1.04, respectivamente. EFE y CL siguen desconocidas, no se convirtieron en cero. Ninguno alcanza el umbral candidato de 3 apariciones/27 outs según la fuente básica; no se ejecutó proyección canónica ni publicación. Regresión bateo/nacional/noviembre: tarjeta de liderato provisional revisión 1 y tabla H/HR/CI/AVE operativas, con datos históricos faltantes; no certificar ganador ni reconstruir históricos. Se mantiene abierta la sesión en la vista previa. Sin SQL, APK ni cambios en producción ni actor.
