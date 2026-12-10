# PF-10 · Activación inmediata del despachador

La transacción requiere la bandeja de la propuesta 59, pg_net y la versión candidata del mismo worker LAB que atiende el cron y los recibos. Se conserva el cron para recordatorios y respaldo. La ruta wake consume un UUID de un solo uso que caduca en 45 segundos. El transporte no recibe el secreto permanente del remitente, datos de cuentas ni tokens de dispositivos. El worker usa el mismo reclamo y control de vigencia para ambos disparadores.

Instalar SQL y desplegar el worker solo bajo autorización. Puede desplegarse primero el worker y luego aplicar la transacción. La ruta de wake no recibe llamadas hasta que se active el trigger. Confirmar que el gateway de la función existente admite el mismo esquema de autenticación de la ruta de recibos. El ensayo usa PostgreSQL 17.11 con transporte simulado y confirma rollback, coalescencia por transacción, concurrencia, caducidad, permisos y preservación de la bandeja ante fallo. El ensayo del worker simula las RPC y Firebase. La latencia de pg_net, entrega Android y sonido requieren validación en el entorno autorizado.

Para revertir, aplicar reversion.sql para retirar solo el disparador y sus comprobantes efímeros. Si se revierte el worker, usar la versión anterior de este mismo remitente. El cron y el historial permanecen disponibles. [Huellas SHA-256](SHA256.txt).
