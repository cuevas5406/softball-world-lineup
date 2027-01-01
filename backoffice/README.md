# Backoffice Oficial SWL V5.9

Esta rama prepara exclusivamente Oficial. No reutilizar el proyecto, despliegue, clave, cuentas ni permisos de LAB. El portal valida la URL exacta de Oficial y solo admite una clave publicable; usa una clave de sesión distinta.

## Empaquetado

- Fijar un commit de `publicacion-V5.9`.
- `SWL_SDK_BUNDLE`: SDK ESM revisado, con versión fijada.
- `SWL_OFICIAL_PORTAL_PUBLISHABLE_KEY`: clave publicable de Oficial, verificada contra su proyecto, nunca `service_role`.
- Ejecutar `node --test backoffice/*.test.mjs` y `node backoffice/build.mjs` con Flutter y Dart compatibles con el lockfile.
- Publicar únicamente el contenido completo de `backoffice/dist` en un proyecto independiente de Cloudflare Pages. No reemplazar ni desplegar sobre `swl-backoffice-lab`.

Antes de habilitar operadores: comprobar MFA, ausencia de permisos por defecto, auditoría, persistencia de sesión y ausencia de tráfico LAB. No incorporar cuentas o permisos de prueba. La publicación requiere verificar el paquete real y sus dependencias.
