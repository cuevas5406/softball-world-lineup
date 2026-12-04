# Corrección 07 · Prevalidación de LAB — 4 de diciembre de 2026

## Instalación detenida

Proyecto LAB `wgeziptdoabyicufnrfk`, PostgreSQL 17.11. Archivo del commit `43b4dcbf13afa15f75d897c542bfa884cbe9b438` verificado byte por byte con SHA-256 `db691277f9bdb7c84d018118f9efbd0c9627966730c7811f672b48c1c9205e77`.

Las consultas de LAB fueron de solo lectura. Confirmaron 20 partidos, 510 jugadas y 34 peloteros, ausencia de la RPC de reclamación, bandeja y triggers nuevos, y las siguientes huellas de filas de partido:

| Partido | MD5 del JSON de la fila |
| --- | --- |
| SWL-192233 | `8b864458b8201ced29fd4fccd7997b6d` |
| SWL-044847 | `7c36ae9233c319bd423e4266f05d6cc8` |

En una réplica desechable con PostgreSQL 17.5, el ensayo publicado pasó. Una prueba adicional comprobó que un partido sin reto asociado puede iniciar. La prueba de ampliación reprodujo dos fallos con el SQL autorizado:

1. Confirmar una alineación, retirar al pelotero antes de reclamar avisos y llamar a la RPC como servidor. El aviso de participación original aún se reclama para envío.
2. Registrar un token con una cuenta y volver a registrarlo con otra sin que haya concluido la revocación previa. La RPC devuelve la respuesta normal, pero el token sigue vinculado a la primera cuenta. La app intenta revocar e invalidar al cerrar sesión, aunque un fallo en esa ruta deja el vínculo anterior.

Los recordatorios reprogramados ya quedan excluidos de la reclamación por el horario vigente. Los dos fallos anteriores detienen la instalación antes de abrir una transacción DDL en LAB. Quedan pendientes la regresión integral del motor con los triggers instalados, el cotejo completo de datos y permisos y la verificación posterior a un COMMIT. Para otra revisión se requiere un archivo corregido y una autorización vinculada al nuevo commit y SHA-256.

## Auditoría externa de solo lectura

- El repositorio ya declara el proyecto Firebase `softball-world-lineup`. El paquete de `android/app/google-services.json` coincide con el `applicationId` `com.softballworld.lineup.softball_world_lineup`. Esto confirma la compatibilidad declarada del cliente. La habilitación actual de FCM HTTP v1, la separación del proyecto respecto de producción y los permisos IAM del remitente quedan por verificar en la consola del proyecto. La cola histórica tiene 9 filas marcadas entregadas, 2 en los últimos siete días y 0 pendientes en el momento del cotejo. Estos registros prueban actividad del flujo previo, pero por sí solos no identifican la API utilizada ni confirman recepción en Android.
- LAB ya tiene la Edge Function `swl-fcm-dispatch` activa, versión 7, y el job `swl-push-dispatch-minute` activo cada minuto. Antes de habilitar un remitente nuevo, comprobar la relación efectiva entre ambos y programar una transición con un solo remitente por evento. LAB ya tiene `pg_cron`, `pg_net` y `supabase_vault`. No se modificaron el cron ni la función existentes.

## Configuración pendiente después de corregir y aprobar el SQL

1. En el proyecto Firebase existente, abrir **Configuración del proyecto → Cloud Messaging** y verificar **Firebase Cloud Messaging API (V1)**. En **General → Tus apps**, comprobar que la app Android con el paquete anterior pertenezca al proyecto previsto para LAB. Reutilizar el archivo Android existente si coincide. Si no coincide, obtener el archivo de la app correcta del proyecto autorizado, conservando la firma LAB.
2. Revisar el principal usado por el remitente anterior, la API y el permiso de envío, sin extraer ni mostrar claves. Para el worker candidato se necesitan `SWL_FIREBASE_SERVICE_ACCOUNT_JSON` y `SWL_NOTICE_WORKER_SECRET` como secretos del servidor, además de `SUPABASE_URL` y `SUPABASE_SERVICE_ROLE_KEY` provistos por Supabase. Si falta un secreto, configurarlo solo con autorización específica. No se requieren credenciales privadas en Flutter.
3. Acordar un cambio del cron existente o una transición equivalente. Tras probar en LAB un envío controlado y resolver la superposición con el remitente anterior, usar Supabase Cron con `pg_net` y Vault. No mantener dos trabajos por minuto para el mismo flujo. Un trabajo por minuto equivale a 43.200 invocaciones en 30 días si ejecuta una función por tic. FCM no tiene cargo directo por mensajería. Las invocaciones, el plan, el cómputo y la transferencia de Supabase pueden consumir cuota. Confirmar plan y uso de la organización antes de activar.
4. Verificar en Android con dos cuentas y al menos dos dispositivos, incluyendo cambio de cuenta sin red, token rotado, participación retirada, recordatorio reprogramado y recepción en segundo plano. Confirmar una sola entrega por aviso y dispositivo.

Referencias: [FCM HTTP v1](https://firebase.google.com/docs/cloud-messaging/send/v1-api), [precios Firebase](https://firebase.google.com/pricing), [programación de Edge Functions](https://supabase.com/docs/guides/functions/schedule-functions), [uso y costes de invocaciones](https://supabase.com/docs/guides/platform/manage-your-usage/edge-function-invocations).
