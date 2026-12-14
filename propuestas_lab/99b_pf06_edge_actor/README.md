# 99B · Revisión SQL de PF-06 Edge

Candidata para LAB `wgeziptdoabyicufnrfk` con 81 vigente y 99 sin instalar. Mantiene el worker y el contrato Flutter del corte `e68e94b`. El actor validado por Supabase Auth entra como UUID explícito. El worker no escribe parámetros reservados de JWT. Los auxiliares privados reutilizan identidad, roster, consentimiento, retención y auditoría. El predicado de equipos incluye administradores revocados y mánagers vigentes y su huella se coteja con el contrato real de LAB. Los cuerpos de las RPC antiguas quedan intactos y se retira su ejecución a roles de aplicación durante el corte.

El instalador conserva el nivel READ COMMITTED requerido por 81, verifica cuerpos y tablas vacías, crea el rol dedicado NOLOGIN y habilita solo su acceso a la envoltura. Las tablas documentales guardan exclusivamente el sobre de Edge. La reversión, con autorización independiente y tablas documentales vacías, retira auxiliares y rol y restablece la ejecución de 81. Con filas existentes se requiere migración aparte.

## Secuencia operativa

1. Autorizar específicamente el archivo y SHA-256 de 99B. Comprobar línea base de todos los datos, permisos del rol, rechazo de clientes antiguos, integridad de cron y preservación antes y después del COMMIT.
2. Autorizar LOGIN y provisión de secretos por separado. Designar operador y custodio y comprobar un canal de alta de la credencial PostgreSQL que mantenga contraseña y verificador fuera de trazas. El [operativo Edge](../99_pf06_edge/OPERACION-LAB.md) sigue aplicando en esta etapa. El ayudante de claves genera y recupera automáticamente la clave documental mediante RSA-OAEP, sin uso de PowerShell, copia manual de la clave ni cambios en el motor anterior. Mantener la identidad RSA privada en custodia externa y registrar solo huella del respaldo cifrado y resultado de recuperación.
3. Autorizar por separado el despliegue de Edge y la validación de TLS, permisos reales, canarios sintéticos, recuperación, auditoría y continuidad del cron. Completar antes del uso real el retiro de clientes documentales obsoletos, el tratamiento de credenciales expuestas y la recuperación certificada.
4. Para retiro reversible se necesitan dos operadores LAB AAL2 y un reto sintético elegible. La designación y la prueba de solicitud, segunda aprobación, restauración y auditoría requieren autorización separada. El ensayo local de 78 permite avanzar sin esperar PF-06.

`ensayo.py` requiere PostgreSQL 17.11 desechable sobre loopback. Comprueba aislamiento, ausencia de cambios de claims, actor explícito incluso con claims diferentes, denegación para operadores revocados y mánagers vencidos, consentimiento, auditoría, rechazo de las RPC viejas, despachador preservado y reversión con tablas vacías. La conexión real y provisión de secretos siguen pendientes de autorización.

[Huellas SHA-256](SHA256.txt)
