# V5.9 · Corrección 07 · Notificaciones deportivas

Candidata exclusiva para LAB `wgeziptdoabyicufnrfk`. La [transacción propuesta](SWL-V59-Notificaciones-transaccion-LAB.sql) tiene SHA-256 `571a48e9c82a4f2710aa33b5e699efddc3b48ec489c252b5381bd825b980ecbe`. La [reversión](SWL-V59-Notificaciones-reversion-LAB.sql) tiene SHA-256 `c99370b804d58641e4f33d4b6d070b41e200e341c4f3466966a6d8dcb9d874cd`. Cada operación requiere autorización independiente.

## Aplicación y destinatarios

- El Hub muestra una campana con contador consultado en segundo plano. El centro permite ver el historial, marcar avisos y cambiar preferencias. La negativa a la solicitud Android conserva el centro interno.
- Los cambios confirmados de retos, partidos, solicitudes de cancelación y alineaciones originan los avisos. Retos y decisiones administrativas se limitan a mánagers de los equipos correspondientes. Las alineaciones confirmadas generan un aviso privado para el pelotero vinculado. Los favoritos de Fanático solo reciben eventos deportivos. Un jugador favorito requiere visibilidad vigente y participación confirmada para determinar esos destinatarios.
- Las preferencias, el historial y el registro de dispositivos usan la identidad autenticada. El evento tiene una clave única por cuenta y la entrega una clave única por aviso y dispositivo. Un dispositivo no puede reemplazar el registro de otra cuenta con una llamada de registro.
- En un encuentro confirmado con horario futuro, el mánager local puede preparar las alineaciones y pedir un inicio inmediato. Solo el rival puede responder, con revisión vigente y equipos autorizados. La aceptación actualiza el horario, y el motor queda habilitado para iniciar por su RPC existente cuando ambas alineaciones sean válidas. Los demás encuentros conservan su ruta habitual.
- Los recordatorios se programan para 24 h, 1 h y 15 min por horario confirmado. Cambiar horario invalida los anteriores. El proceso vuelve a comprobar el reto y el estado del partido antes de generar el aviso y reclamar un push. Los recordatorios con más de cinco minutos de retraso se descartan.

## Configuración externa pendiente

El centro requiere instalar la transacción. Para que los recordatorios aparezcan puntualmente, un servicio autorizado debe invocar `swl_v59_notice_tick()` periódicamente. El [worker de Edge Function](worker/index.ts) lo hace y entrega avisos por FCM HTTP v1. Una vez autorizado, desplegarlo solo en LAB y programar una llamada POST cada minuto con el secreto del worker. Verificar que la cola anterior de SWL carezca de un remitente activo antes de habilitar el nuevo, para evitar duplicidad entre sistemas.

Confirmar que Firebase Android de LAB corresponde a la APK consolidada y que FCM HTTP v1 está habilitado en ese proyecto. Configurar como secretos del servidor `SWL_FIREBASE_SERVICE_ACCOUNT_JSON` y `SWL_NOTICE_WORKER_SECRET`. El entorno Supabase aporta `SUPABASE_URL` y `SUPABASE_SERVICE_ROLE_KEY`. El programador debe custodiar el secreto y no registrar cabeceras ni tokens. El remitente emite señales FCM de datos sin texto visible, con TTL cero y sesión destinataria. Flutter valida la sesión local antes de reaccionar. La revisión 07.2 añade la presentación nativa protegida por cuenta, sesión y vencimiento.

El worker evita reintentar un envío de resultado incierto. Esto prioriza evitar duplicados y puede dejar un push sin entregar si se interrumpe el envío. El aviso ya registrado permanece en el centro. Los favoritos locales se importan desde la experiencia Fanático al abrirla por primera vez tras habilitar el backend. Las modificaciones posteriores intentan sincronizar el nuevo estado.

## Validación y reversión

- **Integración aislada.** PostgreSQL 17.5 mediante PGlite 0.4.3, sin conexión a LAB. El [ensayo](ensayo.mjs) ejercita roles, preferencias, participación, privacidad administrativa, tres plazos de recordatorios, cambios de horario, adelanto y rechazo, cancelación, inicio y resultado, marcación, deduplicación y varias inscripciones de dispositivo. Reproducción con `node ensayo.mjs /ruta/a/@electric-sql/pglite/dist/index.js`.
- **FCM simulado.** `node worker/ensayo.mjs` comprueba autorización del worker, firma JWT, payload, confirmación y comportamiento ante entrega incierta con HTTP simulado.
- **Pendiente de LAB y Android.** Permiso concedido y denegado; recepción real en primer plano, segundo plano y aplicación cerrada; apertura al tocar el aviso; rotación y revocación; dos dispositivos; reloj y programación periódica. No se desplegó el worker, no se configuró un programador y no se generó APK.

La reversión exige detener antes las llamadas periódicas y el worker. La transacción de reversión retira los triggers y RPC y conserva tablas privadas e historial. Deshabilitar el acceso del worker y revocar secretos mediante un cambio operativo autorizado.

## 07.1 · Transición controlada

La revisión invalida avisos de alineación retirados o cancelados, conserva el historial entregado y vuelve a emitir al reincorporar. El reclamo y la autorización inmediatamente anterior a FCM contrastan alineación, cuenta y sesión. La rotación sustituye el token activo de la sesión. La huella del token anterior conserva su titularidad sin guardar el valor revocado en el historial.

1. Reutilizar la función `swl-fcm-dispatch` y el cron `swl-push-dispatch-minute`. Su código activo usa FCM HTTP v1 y las tablas antiguas `swl_push_outbox` y `swl_push_devices`.
2. Tras autorización específica, pausar el cron existente, dejar terminar las ejecuciones en curso y registrar la hora UTC de corte. Conservar ambas colas y el historial. Registrar o conciliar cualquier aviso anterior pendiente antes de reanudar.
3. Actualizar la función existente en LAB, configurar el secreto del worker y `SWL_NOTICE_CUTOVER_UTC`, y verificar el proyecto Firebase existente y el permiso IAM de envío. El trabajador comprueba el host de LAB. Reutilizar el cron existente y ajustar su destino y autorización si hiciera falta. No ejecutar dos remitentes simultáneamente. El corte excluye mensajes anteriores y la cola nueva contrasta los retos ya entregados por la cola vieja.
4. Para revertir el corte, pausar el cron, esperar el cese de envíos, conservar ambas colas y conciliar avisos pendientes antes de restaurar la versión anterior del remitente y reactivar un solo cron. Si corresponde, aplicar por separado el SQL de reversión.

La validación de esta candidata incluye `ensayo.mjs`, `ensayo-motor.mjs` (triggers instalados sobre el fixture deportivo con RPC versionadas) y el remitente simulado. La regresión en dos conexiones PostgreSQL, la suite Flutter de este cambio y la validación física Android quedan pendientes. La bandeja en segundo plano requiere una presentación que compruebe la sesión activa antes de mostrar el aviso.

## 07.2 · Presentación Android y pruebas aisladas

El receptor Android acepta mensajes de datos de FCM mediante el permiso de Google Play Services. Compara cuenta, sesión y vencimiento con la vinculación local que Flutter activa después del registro confirmado. Presenta solamente un aviso genérico, usa el logo oficial existente como icono grande y un dibujo monocromático como icono pequeño. Android controla sonido y vibración desde el canal **Avisos deportivos SWL**. Al pulsar, la actividad y Flutter vuelven a comprobar la sesión antes de abrir el centro. El cierre de sesión limpia la bandeja local antes de solicitar la revocación remota.

FCM usa prioridad alta y TTL cero para reducir señales tardías. Una entrega ya aceptada por el servicio externo no se puede retirar desde el remitente. La última comprobación de agenda y sesión ocurre antes de entregarla a FCM y el receptor vuelve a validar identidad local. Android requiere abrir la aplicación de nuevo tras detenerla forzosamente desde Ajustes. Estado cerrado normal, ahorro de batería, permisos, vibración y cambio de cuenta requieren pruebas físicas. El token o la vinculación vencidos impiden mostrar el aviso hasta restablecer el registro.

El workflow PostgreSQL aislado usa dos clientes independientes sobre una instancia desechable y comprueba conflicto de registro, reclamación concurrente y revocación entre reclamo y autorización. El ensayo de participación, cancelación y reincorporación comprueba los cambios de estado secuencialmente en la misma instancia. Se conserva el procedimiento de transición 07.1 con un solo cron y el mismo remitente. No ejecutar en LAB sin autorización que identifique el nuevo commit y SHA-256.

## Candidata posterior a la instalación 07.2 · Vigencia al recibir

El archivo previamente instalado conserva su SHA-256. La propuesta independiente
[`SWL-V59-Notificaciones-vigencia-propuesta-LAB.sql`](SWL-V59-Notificaciones-vigencia-propuesta-LAB.sql)
añade una RPC de solo lectura para `service_role`. SHA-256
`eaa553efa7f0587c0d5345c1425e70d3901133cbc6da4dcb63ca0a27810ecacb`.
La reversión elimina esa RPC y conserva colas, historial y configuración. SHA-256
`1fa093474ae7745c94873c43603e20cd4362849afb3ef5e37e2db75240d1f926`.

- `swl-fcm-dispatch` conserva `Authorization: Bearer` y verifica con `SWL_PUSH_DISPATCH_SECRET`. Reutiliza `FCM_SERVICE_ACCOUNT_JSON` y exige que su `project_id` sea `softball-world-lineup`. Conserva la URL fija de LAB y `SWL_NOTICE_CUTOVER_UTC` como barrera entre colas. La ruta de confirmación de Android usa el mismo remitente y acepta exclusivamente comprobantes firmados de alcance limitado. No requiere un nuevo secreto de Firebase ni otro cron.
- Los recordatorios caducan a los diez minutos desde su creación o al inicio oficial programado, lo que ocurra primero. Los demás avisos tienen hasta dos minutos desde su creación. Android publica solo después de comprobar en servidor la sesión, el dispositivo, las preferencias y la vigencia del aviso. Un aviso vencido, leído, ligado a un token rotado o referido a un recordatorio reprogramado, iniciado o cancelado no se publica. Si la comprobación falla por conectividad, el historial interno conserva el tratamiento previo.
- La vinculación local guarda cuenta, sesión y huella del token FCM. La recepción con la app cerrada verifica la sesión real y el registro vigente en el servidor aunque venza el JWT de acceso de Flutter. La recepción no renueva ni prolonga la sesión ni almacena un token de refresco en el receptor. Se conserva el límite de 30 días desde el último registro del dispositivo y la renovación normal al abrir la app o rotar el token. El cierre de sesión limpia la bandeja y la vinculación antes de intentar revocar en red.
- FCM puede conservar temporalmente una señal aceptada. La comprobación ocurre inmediatamente antes de mostrar el aviso genérico. Una cancelación posterior a esa comprobación puede coincidir con la publicación por una carrera de red y no retira automáticamente un aviso ya visible. El centro aplica el estado real al consultarlo. Los avisos anteriores al corte y la cola original se conservan conforme al procedimiento previo.
- Antes de reanudar el cron, validar en LAB el proyecto, la cuenta de servicio, la configuración de autenticación del gateway de la función existente, la presencia de la RPC y una llamada controlada por cada ruta. Cada recibo que Android revalida implica una invocación adicional de Edge y una consulta, además de las invocaciones del cron.
- En reversión, primero pausar y drenar con autorización, restaurar la versión previa del mismo remitente y su configuración, y conciliar las entregas antes de reanudar el mismo cron. Si se autoriza revertir la RPC, usar exclusivamente el archivo de reversión anterior después del drenaje. Las señales en tránsito de la versión nueva fallarán de forma segura sin confirmación del servidor.
- La APK consolidada debe probar recepción en primer plano, segundo plano y cierre normal, así como detención forzosa, múltiples horas sin abrir, reenvío después de reconexión, cambio de cuenta sin conexión, revocación, rotación, avisos seguidos, sonido, vibración y ambos estados del permiso. Probar un recordatorio recibido antes y después de reprogramar, iniciar y cancelar el partido.
