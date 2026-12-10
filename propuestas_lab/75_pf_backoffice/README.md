# PF-19 · Contrato del Backoffice privado

La candidata exige una sesión vigente con AAL2 y permisos separados para campañas y revisión de estadios. Registra las mutaciones exitosas en auditoría privada. Restringe las RPC administrativas heredadas y conserva sus permisos para la reversión. La consulta deportiva solo devuelve fotos aprobadas. Instalar después de 69 → 71 → 72 y con el contrato V5.9 de campañas.

El ensayo SQL instala las dependencias archivadas en PostgreSQL 17.11 y comprueba permisos, auditoría, fotografías, preservación de datos y restauración de ACL. Usa cuentas y claims sintéticos. El ensayo MFA usa GoTrue v2.185.0 real y SDK JS 2.120.0 en localhost para reproducir el flujo sin factor, OTP incorrecto, expiración y cancelación del desafío, AAL2 y cierre de sesión. Simula la respuesta de la RPC de permisos en el ensayo de Auth. La evidencia de Chromium cubre el arranque del paquete local con SDK real y el retiro de formularios y fotos con respuestas controladas.

Pendiente cotejar las definiciones, propietarios y permisos efectivos del catálogo LAB y comprobar el flujo operativo completo allí y en Android tras la instalación autorizada. Las huellas de candidata y reversión están en [SHA256.txt](SHA256.txt).
