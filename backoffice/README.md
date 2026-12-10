# Portal inicial PF-19
No desplegar. Requiere inicializar un cliente Supabase autenticado antes de cargar app.mjs; no incluye claves ni SDK. Solo lectura; MFA TOTP previamente inscrito. Prueba: node backoffice/access.test.mjs. Pendientes integración, alta MFA, edición, fotos, auditoría y cierre de rutas antiguas. No sustituye el Backoffice móvil.

Formulario de campañas incorporado: creación general, edición conserva equipo y revisión, fechas dominicanas, consulta antes de reintentar ante error. Pendiente prueba en navegador y cliente real. Ejecutar también node backoffice/campaign-form.test.mjs.

Inicialización LAB: startup.mjs carga config.json (no incluida) y vendor/supabase.mjs (pendiente de empaquetado revisado). Solo acepta URL LAB exacta y clave sb_publishable_; rechaza claves secretas y JWT antiguos. Sesión no persistente y sin detección de tokens en URL. Sin SDK/config válidos se bloquea todo acceso. No desplegar. No se ha conectado a LAB.
