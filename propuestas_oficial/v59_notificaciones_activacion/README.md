# Activación del transporte FCM — V5.9 Oficial (candidata)

Alcance: exclusivamente proyecto Oficial epqyabaegmyjtwqezvbc, rama publicacion-V5.9; no LAB, datos de prueba ni credenciales en Git.

Precondiciones verificadas 2027-01-01: Firebase swl-oficial recibió HTTP 200 con validate_only=true y no entregó mensajes; prueba temporal retirada y código original de Edge restaurado exactamente. Los RPC de avisos existen y anon/authenticated no pueden ejecutar tick, claim o redeem. pg_net y pg_cron no estaban instalados. El trigger de wake existente era un stub deliberado.

Instalación requiere autorización específica del arquitecto. Mantener SWL_OFICIAL_PUSH_ENABLED distinto de true hasta validar las dos extensiones y permisos, registrar secreto aleatorio exclusivo en Edge y fijar el corte temporal UTC. El trabajo de respaldo se ejecuta una vez por minuto e invoca tick y emite un wake UUID de un solo uso. Las notificaciones inmediatas encolan por lote; los errores de cola no deben abortar una escritura deportiva. No se añade una credencial persistente en PostgreSQL. La cola HTTP queda inaccesible a los roles cliente, y el endpoint solo recibe tokens temporales para redeem. Las pruebas de un teléfono y dos dispositivos quedan pendientes de AAB.

Ensayo: PostgreSQL 17.11 aislado, con tablas y API de pg_net y pg_cron simuladas; no hay tráfico de red. Pasaron lote vacío, wake único por lote, destino oficial, consumo único, expiración/limpieza, respaldo cron, preservación de escritura ante error y reversión. No certifica la instalación real de extensiones ni entrega en Android. Reversión desprograma solo este trabajo y restaura stub; deja extensiones instaladas con ACL restrictiva (sin drop cascade). Desactivar primero el envío en Edge. No ejecutar instalación o reversión en LAB.

Instalación: SHA-256 382fbe12a6efdb8dd3775c7ff2aa38602c381c274bd591ef3c96dddbe6027a87
Reversión: SHA-256 d2917686ea63c25491d510b92e7a507646397e039161194e0259db0efd5a89de
