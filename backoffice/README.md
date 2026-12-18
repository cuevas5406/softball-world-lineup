# Backoffice privado SWL V5.9

Portal LAB para campañas, revisión de estadios y retiro administrativo de Agenda. Requiere sesión autorizada, TOTP inscrito y permisos separados según las propuestas 75 y 78. Las funciones administrativas existentes siguen disponibles según sus permisos de servidor.

## Verificación local sin despliegue

El empaquetador `node backoffice/build.mjs` recibe la ruta de un SDK Supabase ESM revisado en `SWL_SDK_BUNDLE`. Usa una clave publicable en `SWL_PORTAL_PUBLISHABLE_KEY`. El portal comprueba la URL exacta de LAB y rechaza claves privadas. Para verificar solo el paquete, usar `sb_publishable_fixture` y mantener simuladas las solicitudes de Auth y RPC. La carpeta generada es `backoffice/dist`.

Ejecutar `node --test backoffice/*.test.mjs`. La validación operativa con MFA y cuentas de cada ámbito requiere aplicar las dependencias autorizadas de LAB y comprobar los permisos efectivos. La publicación del portal se autoriza por separado.

Publicar como raíz de Cloudflare Pages el contenido completo de `backoffice/dist`, generado con el SDK ESM aprobado y una clave publicable del proyecto LAB. La raíz de origen `backoffice/` carece de `config.json` y del SDK empaquetado. Para validar el despliegue, abrir su URL LAB y comprobar que muestra el formulario de acceso, que un operador LAB puede completar MFA y que la foto autorizada de un estadio cabe en el panel móvil y de escritorio. Mantener la publicación y la comprobación con cuentas reales dentro del LAB.

## Publicación LAB pendiente de autorización

1. Fijar el commit de `pruebas-de-V5.9` autorizado para el despliegue. Ejecutar `node backoffice/build.mjs` con el SDK ESM revisado y la clave publicable LAB que ya utiliza el proyecto. Mantener las credenciales de administración y firma fuera del paquete.
2. Antes de publicar, comprobar que `backoffice/dist` contiene `index.html`, `config.json`, `vendor/supabase.mjs` y los módulos del portal. Confirmar que la URL de `config.json` corresponde a `wgeziptdoabyicufnrfk`.
3. Tras la autorización, publicar el contenido de `dist` como raíz de una vista previa en el proyecto existente `swl-backoffice-lab` de Cloudflare Pages. Conservar la URL de la publicación de referencia para volver a ella si falla la validación.
4. Verificar el formulario de acceso, MFA y una foto de estadio con una cuenta LAB autorizada. En móvil y escritorio, confirmar que la foto cabe en su panel y conserva sus proporciones. Las métricas comerciales requieren la instalación separada de la propuesta 101.
