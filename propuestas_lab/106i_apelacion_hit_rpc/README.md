# PF106-I — Fachada autenticada H→FC (candidata)
No ejecutar sin autorización independiente. Dos RPC exclusivas, autenticadas, SECURITY DEFINER search_path vacío, roles anónimo/service_role sin EXECUTE, helpers H conservan ACL privado y verifican actor, revisión, versión, ventana y estado. Deshacer específico H; genérico rechaza. Dependencias H por huellas prosrc; no modifica funciones anteriores. Reversión elimina solo fachadas; deja helpers y auditoría. No certifica HTTP PostgREST ni CL activa. 
- Instalación SHA-256: 3d9f43982dcccd07bb1732892e360cc56aab7ea0ab5d141df890dab6da8d9c02
- Reversión SHA-256: bd7bac51de688e1af09a083305cdad093b36f1e34755b2be2217b4a931ad8dd3
- Arnés SHA-256: 8a56b06abcf68fd6badd348770ee5f84c4d374de009920af8a2830aded9df52c
Arnés propuesto: regresión autorizada H r2, 1B/2B/3B bajo authenticated, rechazos rival/revisión/stale y undo genérico, restauración de hit, ACL y reversión exacta. Candidata no ejecutada. Flutter flag SWL_APPEAL_HIT_ENABLED false.
