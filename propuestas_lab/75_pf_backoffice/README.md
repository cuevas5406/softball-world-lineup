# PF-19 — Contrato inicial del portal privado

Candidata no autorizable. Reutiliza las RPC de campañas y revisión de estadios, exige sesión vigente y AAL2 en servidor y separa permisos de publicidad y revisión. Registra mutaciones exitosas en auditoría privada sin copiar datos de formularios. No concede permisos a ninguna cuenta. Depende de las propuestas 69→71→72.

Las RPC administrativas heredadas permanecen intactas por mandato de continuidad: por tanto, todavía NO se garantiza MFA para todos los caminos administrativos. Antes del corte definitivo se requiere proteger o retirar las rutas heredadas, validar sesiones y claims reales, foto privada de estadio, roles revocados, errores, concurrencia y auditoría; añadir portal web, flujo TOTP, pruebas, reversión y huellas. No desplegar ni instalar.

Ensayo aislado: permisos separados, AAL1/AAL2, sesión ajena, revocada y caducada, auditoría, revisión de campaña y reversión. Usa el contrato archivado real de campañas y fixtures de estadios y Auth; no certifica las RPC de estadios instaladas ni la autenticación MFA real. CI pendiente.
