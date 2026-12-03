# Créditos defensivos privados V5.9

El candidato de instalación y la reversión requieren autorización independiente. El ensayo corrige el modelo del piloto PostgreSQL 16 y se ejecuta en un contenedor PostgreSQL 17.11 del runner sin conexión a Supabase.

| Contrato de LAB | Preparación de V5.9 |
| --- | --- |
| ID bigint, clave de evento, unicidad por partido y versión | FK bigint en tabla privada y comprobación de unicidad al instalar |
| Historial público y suscripción Realtime existentes | Se conserva el evento público y su JSON. El cliente fusiona créditos autorizados por versión después de leer la jugada |
| Roles anon, authenticated y service_role | Sin SELECT directo en la tabla. RPC V5.9 solo para authenticated y verificación de identidad, consentimiento o mánager del partido |
| Box Score V5.7 con huella conocida | Validación de huella y RPC V5.9 separada. Sin reemplazar la función V5.7 |
| Motor con triggers de corredores, participación, knockout y mánager | La RPC llama al motor existente. El ensayo reutiliza los triggers versionados de knockout, mánager, participación e inicio. Los demás contratos de anotación siguen simulados |
| Históricos sin créditos individuales | No hay backfill ni estimación individual |

El ensayo verifica bigint, bloqueo de una versión anterior, privacidad de la proyección por identidad, privacidad del JSON de eventos, permisos, perfiles, campañas y rollback completo. Una prueba adicional usa dos sesiones reales en el contenedor, comprueba la espera por el bloqueo y exige una sola jugada y un solo crédito. El error intencional de PostgreSQL comprueba que el workflow detecta fallos incluso cuando usa tee.

## Plan de instalación y reversión

1. Confirmar huellas y metadatos del motor, comprobar que no haya instalación V5.9 previa y validar las definiciones de triggers en una réplica. Ensayar sustitución, posición, cambios de entrada, doble play, Deshacer y dos transacciones concurrentes. Verificar secuencias y partidos históricos.
2. Tras esa evidencia, solicitar autorización para el archivo exacto. Mantener las funciones de Flutter desactivadas. Aplicar la transacción y verificar permisos y recuentos antes de habilitar el cliente. No añadir cuentas de Backoffice sin autorización. Las campañas vigentes se proyectan a sesiones autenticadas y conservan sus límites de alcance.
3. Ante un fallo antes del COMMIT, hacer ROLLBACK. Para reversión posterior, desactivar primero las opciones Flutter y ejecutar la propuesta de reversión autorizada. Retira las RPC nuevas y conserva los datos privados bajo RLS, sin modificar eventos, partidas, secuencias ni objetos V5.7. Una reinstalación tras esa reversión necesitará reconciliar las tablas privadas conservadas.

## Huellas del paquete

- Candidato LAB: `371fe498b510f127b973b45daac5d8c8658513089e654c33a263638f59811835`.
- Reversión LAB: `0baf11364a52917cf90709c95b61d9557fb7371b6db935dc72f969b029b7f30f`.
- Ensayo ensamblado: `358e1d877f5466e8b9aad0f1077234f40c851a57607b7da2d364b883e478d7d5`.
