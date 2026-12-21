# PF106-E — RPC autenticada para reclasificación SF→VB (candidata)
No ejecutar sin autorización. Depende de PF106-B, C y D ensayadas. Expone una RPC nueva y distinta, sin sobrecarga ambigua y sin conceder EXECUTE a roles app sobre el helper privado. Verifica sesión y delega revisión, identidad, versión, ventana y estado a PF106-D. Reutiliza UNDO de PF106-C. Reversión retira únicamente el nuevo acceso, conserva historial y proyección. No habilita SWL_APPEAL_ENABLED ni SWL_APPEAL_SF_ENABLED. Arnés aislado requiere PostgreSQL 17.11 loopback vacío, verifica ACL/actor/doble confirmación/aplicar/Deshacer y reversión. No prueba PostgREST HTTP ni dispositivos. No incluye fuerza ni CL activa.

Instalación SHA-256: eace5794e06cb0986dd6d6cbf0c0968c6380583e36d2f659c85fe193c5e591f0
Reversión SHA-256: 4a557677025a6fb0385f4eed48ccb984764efc2d3d68e88b2c41d0e1e81a68bb
Arnés SHA-256: 36e6023f2503fa0fe6d1ad78d36d68807773cc737a035fb978b8bd7257ef85ca
