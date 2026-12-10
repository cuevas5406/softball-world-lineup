# Backoffice privado SWL V5.9

Portal LAB para campañas, revisión de estadios y retiro administrativo de Agenda. Requiere sesión autorizada, TOTP inscrito y permisos separados según las propuestas 75 y 78. Las funciones administrativas existentes siguen disponibles según sus permisos de servidor.

## Verificación local sin despliegue

El empaquetador `node backoffice/build.mjs` recibe la ruta de un SDK Supabase ESM revisado en `SWL_SDK_BUNDLE`. Usa una clave publicable en `SWL_PORTAL_PUBLISHABLE_KEY`. El portal comprueba la URL exacta de LAB y rechaza claves privadas. Para verificar solo el paquete, usar `sb_publishable_fixture` y mantener simuladas las solicitudes de Auth y RPC. La carpeta generada es `backoffice/dist`.

Ejecutar `node --test backoffice/*.test.mjs`. La validación operativa con MFA y cuentas de cada ámbito requiere aplicar las dependencias autorizadas de LAB y comprobar los permisos efectivos. La publicación del portal se autoriza por separado.
