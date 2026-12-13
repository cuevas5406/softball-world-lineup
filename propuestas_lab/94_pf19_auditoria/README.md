# 94 · Actividad propia del Backoffice · PF-19

Candidata exclusiva para LAB `wgeziptdoabyicufnrfk`. Depende de la tabla y el control MFA de 75, las capacidades de 78 y la publicación editorial de 93. Reutiliza los permisos vigentes. Cada operador puede consultar hasta 50 de sus propias operaciones registradas en los ámbitos que todavía tiene autorizados. La salida contiene acción, fecha e identificador del objeto. Los eventos ajenos, credenciales y documentos privados quedan fuera de la proyección. La unificación de estadios conserva su registro existente en 91.

El archivo agrega una RPC y su ACL en una transacción. Cotejar dependencias, propietario y [SHA-256](SHA256.txt). Comparar las huellas de datos y secuencias antes de confirmar y desde otra sesión. La reversión retira la RPC y conserva la auditoría histórica. Cada cambio en LAB requiere aprobación expresa.

El [ensayo](ensayo.py) requiere PostgreSQL 17.11 desechable en loopback, una base vacía `swl_players_isolated`, Python con psycopg y el puerto local como argumento. Comprueba MFA, permisos por ámbito, separación entre cuentas, revocación y conservación al revertir.
