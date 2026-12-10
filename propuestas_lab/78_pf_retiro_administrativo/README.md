# PF-20 y PF-19 · Retiro administrativo reversible

Depende de 74 (cancelación) y 75 (Backoffice, permisos y auditoría). El alcance de esta candidata es retirar de Agenda retos ya cancelados o rechazados sin partido vinculado ni cancelación pendiente. Los encuentros confirmados pasan primero por la cancelación autorizada de 74. Los partidos vinculados, activos y oficiales siguen protegidos.

La operación exige un operador autorizado con AAL2 y una sesión vigente. Un operador solicita el retiro y otro lo aprueba. Ambos confirman el identificador. El bloqueo del reto y su revisión serializan las decisiones. El retiro solo cambia la visibilidad en Agenda y cada decisión queda en la bitácora de 75. Un operador autorizado puede cancelar una solicitud o restaurar el reto en Agenda. La lista de operadores arranca vacía y su provisión requiere decisión del propietario.

Revertir 78 antes de 75 o 74. La reversión vuelve a mostrar los retos retirados y conserva la bitácora, los retos y los partidos. El ensayo PostgreSQL 17.11 verifica MFA, ACL, confirmación, actores distintos, concurrencia, restauración y preservación de un resultado oficial. [Huellas SHA-256](SHA256.txt).

El detalle de cada reto proyecta hasta veinte entradas de retiro con acción y fecha a operadores con MFA. Las identidades de los operadores permanecen en la bitácora privada. El índice de lectura se retira con la reversión.
