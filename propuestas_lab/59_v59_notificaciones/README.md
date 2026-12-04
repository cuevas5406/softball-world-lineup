# V5.9 · Corrección 07 · Notificaciones deportivas

Candidata exclusiva para LAB `wgeziptdoabyicufnrfk`. La [transacción propuesta](SWL-V59-Notificaciones-transaccion-LAB.sql) tiene SHA-256 `db691277f9bdb7c84d018118f9efbd0c9627966730c7811f672b48c1c9205e77`. La [reversión](SWL-V59-Notificaciones-reversion-LAB.sql) tiene SHA-256 `aee59b486962debd5b265fccfe10d61f4c291e01db599f0e0f0b469ce6855976`. Cada operación requiere autorización independiente.

## Aplicación y destinatarios

- El Hub muestra una campana con contador consultado en segundo plano. El centro permite ver el historial, marcar avisos y cambiar preferencias. La negativa a la solicitud Android conserva el centro interno.
- Los cambios confirmados de retos, partidos, solicitudes de cancelación y alineaciones originan los avisos. Retos y decisiones administrativas se limitan a mánagers de los equipos correspondientes. Las alineaciones confirmadas generan un aviso privado para el pelotero vinculado. Los favoritos de Fanático solo reciben eventos deportivos. Un jugador favorito requiere visibilidad vigente y participación confirmada para determinar esos destinatarios.
- Las preferencias, el historial y el registro de dispositivos usan la identidad autenticada. El evento tiene una clave única por cuenta y la entrega una clave única por aviso y dispositivo. Un dispositivo no puede reemplazar el registro de otra cuenta con una llamada de registro.
- En un encuentro confirmado con horario futuro, el mánager local puede preparar las alineaciones y pedir un inicio inmediato. Solo el rival puede responder, con revisión vigente y equipos autorizados. La aceptación actualiza el horario, y el motor queda habilitado para iniciar por su RPC existente cuando ambas alineaciones sean válidas. Los demás encuentros conservan su ruta habitual.
- Los recordatorios se programan para 24 h, 1 h y 15 min por horario confirmado. Cambiar horario invalida los anteriores. El proceso vuelve a comprobar el reto y el estado del partido antes de generar el aviso y reclamar un push. Los recordatorios con más de cinco minutos de retraso se descartan.

## Configuración externa pendiente

El centro requiere instalar la transacción. Para que los recordatorios aparezcan puntualmente, un servicio autorizado debe invocar `swl_v59_notice_tick()` periódicamente. El [worker de Edge Function](worker/index.ts) lo hace y entrega avisos por FCM HTTP v1. Una vez autorizado, desplegarlo solo en LAB y programar una llamada POST cada minuto con el secreto del worker. Verificar que la cola anterior de SWL carezca de un remitente activo antes de habilitar el nuevo, para evitar duplicidad entre sistemas.

Confirmar que Firebase Android de LAB corresponde a la APK consolidada y que FCM HTTP v1 está habilitado en ese proyecto. Configurar como secretos del servidor `SWL_FIREBASE_SERVICE_ACCOUNT_JSON` y `SWL_NOTICE_WORKER_SECRET`. El entorno Supabase aporta `SUPABASE_URL` y `SUPABASE_SERVICE_ROLE_KEY`. El programador debe custodiar el secreto y no registrar cabeceras ni tokens. Los pushes muestran un aviso genérico en la pantalla bloqueada y abren el centro, que exige la sesión autenticada para consultar el detalle.

El worker evita reintentar un envío de resultado incierto. Esto prioriza evitar duplicados y puede dejar un push sin entregar si se interrumpe el envío. El aviso ya registrado permanece en el centro. Los favoritos locales se importan desde la experiencia Fanático al abrirla por primera vez tras habilitar el backend. Las modificaciones posteriores intentan sincronizar el nuevo estado.

## Validación y reversión

- **Integración aislada.** PostgreSQL 17.5 mediante PGlite 0.4.3, sin conexión a LAB. El [ensayo](ensayo.mjs) ejercita roles, preferencias, participación, privacidad administrativa, tres plazos de recordatorios, cambios de horario, adelanto y rechazo, cancelación, inicio y resultado, marcación, deduplicación y varias inscripciones de dispositivo. Reproducción con `node ensayo.mjs /ruta/a/@electric-sql/pglite/dist/index.js`.
- **FCM simulado.** `node worker/ensayo.mjs` comprueba autorización del worker, firma JWT, payload, confirmación y comportamiento ante entrega incierta con HTTP simulado.
- **Pendiente de LAB y Android.** Permiso concedido y denegado; recepción real en primer plano, segundo plano y aplicación cerrada; apertura al tocar el aviso; rotación y revocación; dos dispositivos; reloj y programación periódica. No se desplegó el worker, no se configuró un programador y no se generó APK.

La reversión exige detener antes las llamadas periódicas y el worker. La transacción de reversión retira los triggers y RPC y conserva tablas privadas e historial. Deshabilitar el acceso del worker y revocar secretos mediante un cambio operativo autorizado.
