# SWL V5.9 — Prueba final LAB · 29/12/2026

Objetivo del arquitecto: concentrar las pruebas físicas el 29 de diciembre, antes de pasar a las pruebas de Google. Fecha objetivo de lanzamiento: 30/12/2026. Este documento es una hoja operativa, no certificación de cierre ni autorización de despliegue oficial.

## 28 de diciembre — preparación
- [x] Preflight de configuración exacta LAB aprobado en commit `94a8c7134fbd7b79f397bdc1bd48101e79f618c9`: [GitHub Actions 52384086763](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52384086763). 505 Flutter, 92 Python, 17 Node, apelaciones con flags desactivados y defensa desactivada aprobadas; SDK UMP nativo simulado solo en widgets. Verificar integración final posterior al corte y SDK real en dispositivo.
- [x] Doble jornada instalada en LAB y habilitada en la APK +14; validación automatizada aprobada. Falta recorrido físico, incluyendo entrega push.
- [ ] Cerrar el enlace seguro de la fuente canónica de pitchers y publicación provisional o identificarlo expresamente como bloqueador/función no certificada. No declarar ganador a partir de históricos incompletos.
- [x] APK LAB V5.9.0+14 consolidada para ambos dispositivos; firma permanente LAB, arranque limpio y actualización +13 → +14 en emulador aprobados. Firma oficial separada; V5.7/V5.8 intactas.

## 29 de diciembre — pruebas de aceptación física
Usar exclusivamente LAB y partidos nuevos de prueba. Preservar los partidos y las identidades existentes. No borrar datos de LAB ni ejecutar SQL como parte de este recorrido.

| Orden | Prueba | Criterio de aceptación |
|---|---|---|
| 1 | Instalación/actualización de la APK consolidada | Mismo código de versión y firma LAB en teléfono y tablet; logo y arranque correctos; acceso y datos conservados al actualizar. |
| 2 | Roles y Agenda | Mánager, pelotero, fanático; desafío/agendado, permisos, notificaciones y visualización consistente. Doble jornada activa; validar KO/SKO. |
| 3 | Motor deportivo y Realtime | Partido nuevo entre Los Jodones y Los 300; anotación de un sencillo, HR, impulsada, out/DP, asistencia, error, cambio de lanzador, carrera limpia/no limpia y Deshacer. Sincronía entre dispositivos; Box Score y acumulados conciliados; no otorgar créditos sin evidencia. |
| 4 | Premios y rankings | H, HR, CI, AVE, criterio MVP aprobado y estadísticas de pitchers EFE, WHIP, CL, K, IP. Comparar cada dato con el Box Score nuevo. Verificar elegibilidad y nulos frente a ceros. Top 100 nacional de bateo y pitcheo habilitado; validar reglas y disponibilidad de datos canónicos. |
| 5 | Backoffice y fanático | MFA, permisos, tarjetas/PNG, patrocinio opcional, estadísticas visibles de solo lectura, notificaciones, navegación y exportación WhatsApp. La [vista de prueba de pitchers](https://pitchers-1dbcb13.swl-backoffice-lab.pages.dev/) ya respondió con sesión real. |
| 6 | Cierre | Registrar fallo, dispositivo, versión, ID de partido y evidencia. Repetir solo el escenario afectado después de una corrección. No dar aprobado a fallos de seguridad, cálculos, sincronización ni funcionalidades obligatorias. |

## Paso posterior a Google
Solo después del resultado físico y la decisión de lanzamiento: preparar el corte oficial, comprobar configuración oficial limpia sin datos deportivos de prueba y firma oficial separada, y validar los requisitos vigentes de Google Play para la cuenta y el canal de pruebas. No cargar APK LAB como versión oficial ni eliminar datos sin autorización específica. No iniciar V6.0.



### Recorrido físico obligatorio: doble jornada r2 (LAB)

Servidor instalado y verificado con preservación de 14 retos, 27 partidos, 630 eventos y 1 identidad existente. Usar una jornada de prueba nueva entre los dos equipos autorizados; no cambiar los partidos históricos. En una APK LAB con `SWL_DOUBLE_AGENDA_ENABLED=true`:

1. En el mánager local, agendar contra el rival registrado. Verificar dos retos distintos, mismo estadio y segundo horario exactamente tres horas después. Enviar una vez; actualizar y confirmar que no se duplican.
2. En el mánager visitante aceptar los dos retos; verificar ambos en Próximos. Mantener un fanático independiente con seguimiento de equipos y permisos de notificación.
3. Preparar los dos partidos cuando corresponda, intentando iniciar el segundo antes de cerrar el primero: debe rechazarse. Anotar el primero hasta KO/SKO reglamentario. Comprobar el nuevo horario del segundo, el aviso de cambio en centro de notificaciones y, con dispositivo habilitado, la recepción push en fanático y mánagers.
4. Antes de iniciar el segundo, probar Deshacer del cierre no firmado cuando el motor lo permite: se restaura el horario anterior, sin perder la jugada/estadísticas. Finalizar nuevamente; comprobar que el segundo queda habilitado. Tras iniciarlo, el primero no debe reabrirse.
5. Registrar captura de ambos horarios y del aviso recibido, versiones de APK, códigos nuevos y resultado de cada dispositivo. No publicar ganadores de premios a partir de evidencia incompleta.

No equivale a entrega real confirmada mientras no se complete el recorrido. La regla no se habilita para producción ni para versiones anteriores.

## Agenda operativa de la mañana · 29/12 · hora dominicana

Horario propuesto, ajustable al inicio real, no una cita fija. Jornada de aproximadamente cinco horas de aceptación, con margen posterior para incidencias. Corte único [V5.9.0+14](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52451192542/artifacts/18115584096); [evidencia Android](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52451192542/artifacts/18116356197). SHA-256 `2dd79e933ea826882c295276426bafb3ccb2a5708eaa77c3a87c409979b647b7`. 512 Flutter y 92 Python aprobados en este corte; 17 Node aprobados en QA previo. No ejecutar otra batería completa de CI sin cambio relevante.

| Hora estimada | Bloque | Prioridad | Evidencia mínima |
|---|---|---|---|
| 08:00–08:20 | Instalación +14, logo, versión y cuentas en teléfono Los Jodones y tablet Los 300; confirmar datos intactos y cambio de rol | P0 | Capturas de versión e inicio de ambos |
| 08:20–09:00 | Agenda, retos, aceptación y doble jornada: crear dos retos a 3 h, evitar duplicados, impedir inicio adelantado del segundo | P0 | Códigos nuevos y horarios; prueba de rival externo separada |
| 09:00–10:30 | Partido completo controlado y sincronizado; usar el script de jugadas de abajo, finalizar por KO/SKO, habilitar segundo y confirmar notificaciones; probar recuperación de conexión | P0 | Historial, ambas pizarras, datos esperados por jugada y avisos |
| 10:30–11:10 | Conciliación Box Score, acumulados, defensa, bateo, pitcheo, MVP, Top 100 y tarjeta deportiva | P0/P1 | Tabla de cifras esperadas/observadas y tarjetas, indicando cobertura |
| 11:10–11:50 | Fanático y Pelotero, Backoffice MFA y autorización, permisos, exportar WhatsApp, patrocinio, promociones, banner y consentimiento | P0/P1 | Prueba de lectura, denegación de acceso indebido, PNG y clic sintético si campaña habilitada; sin clics a publicidad real |
| 11:50–12:20 | Segundo juego, prueba de restauración de horario cuando corresponda, comprobación de cierres e historial; revisar reinicio y persistencia | P0 | Resultado de ambos juegos y bloqueo de reapertura indebida |
| 12:20–13:00 | Dictamen GO/NO-GO y preparación de la siguiente fase | P0 | Registro de aceptación, pendientes, responsable y siguiente acción |

### Guion de control deportivo (partidos nuevos; no alterar los históricos)

- Antes de cada jugada, registrar entrada, outs, bases y marcador. Sencillo: H y AB; jonrón con corredor: H, HR, carreras e impulsadas según jugada; BB no suma AB; elevado de sacrificio y avance, ponche, error y asistencia observada; no inventar créditos defensivos.
- Doble play 3–4–3: con corredor en primera y cero outs, marcar recorrido y verificar dos outs, 2B y 1B con putouts correspondientes, asistencias y reversión. Deshacer; fly atrapado y tiro a primera para retirar corredor, verificar dos outs y créditos. Deshacer cuando corresponda y continuar el partido. Revisar que la interfaz no obligue a introducir manualmente créditos derivables del recorrido.
- Lanzador: sustitución con corredor heredado; carrera limpia, carrera no limpia originada por error, ponche, boleto. Cotejar outs/IP, H permitidos, BB, CL, K, EFE = 18 × CL / outs, WHIP = 3 × (BB + H permitidos) / outs, conforme a cobertura y reglas implementadas. No certificar un valor indeterminado como cero. Probar una apelación y Deshacer si está habilitada para situación reproducible.
- Sincronización: dos pantallas deben coincidir en marcador, entrada, outs, bases, historial y jugadores tras cada jugada crítica. Desconectar/reconectar un dispositivo sin pérdida ni duplicación. Fanático con cuenta independiente de solo lectura; con tercer dispositivo comprobar push en segundo plano, o anotar pendiente si no está disponible.
- Cierre por KO/SKO conforme a reglas de SWL; seguir el recorrido r2 anterior (Deshacer del primer cierre antes de comenzar el segundo, si corresponde, y confirmar bloqueo de reapertura tras inicio del segundo). No imponer un marcador reglamentario distinto al motor. Probar extras con corredor en segunda y cierre ordinario en fixture adicional solo si faltan pruebas físicas y hay tiempo; si no, registrar pendiente explícito.
- Premios: conservar H, HR, CI y AVE, cada uno pesa 25 % en el MVP de bateo según decisión aprobada. Comparar acumulados con período y alcance correctos; revisar nacional/provincia/municipio y empates. Verificar clasificación Top 100 y puesto de tarjeta por identidad exacta; no publicar ganador oficial con datos incompletos. En pitchers, contrastar métricas normales y confirmar fuente canónica real de la publicación; si no hay evidencia elegible, dejar la prueba como pendiente, no forzar ganador.
- Perfiles y formularios: identidad y nombre/apellido, Provincia→Municipio y limpieza de municipio anterior, permisos por equipo; desplegables cerrados de inicio, carga sutil, historial del Fanático y tarjeta. Probar exportación de Box Score/cromito recibido por WhatsApp (sin compartir datos reales fuera del LAB).
- Backoffice: MFA, cuenta sin permiso, auditoría, tarjeta de premio/PNG y patrocinio opcional. Revisar campaña de prueba sin inflar métricas reales y verificar rechazo de acciones no autorizadas. No reasignar operadores ni ejecutar SQL en este recorrido. Captura documental desactivada en +14: no confundirla con una regresión de esta APK; cualquier habilitación requiere decisión separada.

### Clasificación de incidencias y aceptación

- P0: cálculos deportivos incorrectos, datos perdidos/duplicados, sincronización, seguridad/permisos, arranque, cierre y doble jornada obligatoria. Bloquea el paso al corte oficial hasta corregir y verificar el caso afectado.
- P1: premios/rankings, tarjeta/PNG, filtros, publicidad de prueba, presentación y funciones de alcance acordado. Un fallo funcional obligatorio exige corrección o decisión explícita de alcance del arquitecto antes de avanzar. No confundir solo una mejora visual menor con P0.
- P2: mejoras futuras (chat de mánagers, reconstrucción histórica de partidos de prueba y nuevas funciones fuera del corte). No empezar V6.0 ni ampliar alcance hoy.
- Estado de cada prueba: pendiente / aprobada / fallida / no aplicable justificada. Registrar ID, hora, APK, dispositivo/rol, ID del partido, expectativa, resultado y evidencia. Una prueba no realizada nunca se marca aprobada.
- Google Play: después de aprobación física y decisión del arquitecto, revisar estado real de cuenta, canal de pruebas, requisitos vigentes, privacidad/eliminación de cuenta, seguridad de datos, ficha y probadores; preparar AAB oficial con firma y configuración separadas. La meta del 30/12 es avanzar a Google según el estado de la cuenta, no garantizar publicación pública en dicha fecha. No borrar los datos de LAB ni ejecutar SQL adicional, ni subir APK LAB como oficial.

### Incidencia visual MVP — SWL-0019 (29/12, reportada antes de la aceptación física)
- Perfil de Pelotero muestra foto; Top 5 MVP bateo noviembre 2026 nacional muestra PP. En `backoffice/app.mjs`, las filas de premios mapean `photo:row.photoUrl` sin `playerId`, a diferencia de categorías mensuales que sí mapean `playerId:row.player_id`. `playerPhoto` retorna null cuando no tiene foto ni ID; por tanto no consulta el RPC de perfiles filtrado por consentimiento. Es un defecto de integración, no evidencia de pérdida de imagen. Aún falta comprobar los campos exactos de la revisión canónica y visibilidad autorizada del jugador.
- Prueba de aceptación P1: corregir el transporte de identidad exacta en premios de bateo y pitcheo, revisar ganador y Top 5 mes/año, reutilizar la consulta autorizada sin exponer imágenes privadas ni mezclar jugadores por nombre, mantener iniciales cuando no haya consentimiento/foto accesible. Probar foto de perfil permitida y denegada, PNG y vista real SWL-0019. La prueba previa de navegador simulaba fotos en categorías, pero no acreditaba la recuperación de fotos para MVP. Pendiente corrección y ensayo en Backoffice; no requiere por sí mismo una nueva APK ni SQL.

- **Corrección aplicada 29/12:** `16337b1a317ecae08e3a9d7adab3ef8bb8a98479`, mapea el `playerId` canónico en todas las tarjetas de premios y exige coincidencia exacta del `player_id` de perfil; se conserva el manejo de foto publicada e iniciales. El ensayo extendido cubre ambos premios, ganador y Top 5 mes/año, provisional, PNG, denegación y respuesta de identidad ajena: [tarjetas sociales](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52455321512) y [portal](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52455321614) exitosos; [APK omitida](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52455321715). Vista previa Cloudflare [fotos-16337b1](https://fotos-16337b1.swl-backoffice-lab.pages.dev/), 11/11 archivos y Success, arranque hasta Inicia sesión verificado. ZIP SHA-256 `e0c5b7a7020521536ce146fdf868e9e512210d514b920a18a15c02fd556d4027`, SDK y configuración publicable LAB previamente aprobados. Falta comprobación visual con sesión de operador real y SWL-0019; no cambiar privacidad/consentimiento ni inventar foto. Alias fijo no modificado, sin SQL ni APK.

- **Incidencia reabierta por arquitecto; segunda corrección 29/12:** primera vista previa no mostró la foto SWL-0019. El SQL versionado `57_v59_fanatico/SWL-V59-fanatico-transaccion-LAB.sql` define `swl_v59_fan_players` con columna `id`, no `player_id`; la fixture anterior reproducía erróneamente `player_id`. `d79525eb6fb1130babc63640b893685a31910ec4` usa el UUID `id` exacto y pruebas alineadas con contrato real, retorno ajeno, denegación y foto nula. [Tarjetas 52456695078](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52456695078) y [portal 52456695095](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52456695095) aprobados; [APK omitida](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52456695113). Despliegue Preview sobre el mismo alias `fotos-16337b1` confirmado 11/11 Success, inicio de sesión visible; ZIP `2e5a706f1896d02ce814d65550c4c9b2945c856e7ce4b616bef6ab32711c0224`. No se accedió al perfil privado ni se cambió consentimiento; la foto privada del perfil no equivale a foto deportiva expresamente aprobada para directorio/redes. La aceptación de SWL-0019 depende de foto aprobada existente y acceso efectivo; permanece pendiente la verificación física. Sin tocar SQL, APK ni alias fijo.
