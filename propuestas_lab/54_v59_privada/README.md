# Créditos defensivos privados V5.9

El candidato de instalación y la reversión requieren autorización independiente. El ensayo corrige el modelo del piloto PostgreSQL 16 y se ejecuta en un contenedor PostgreSQL 17.11 del runner sin conexión a Supabase.

| Contrato de LAB | Preparación de V5.9 |
| --- | --- |
| ID bigint, clave de evento, unicidad por partido y versión | FK bigint en tabla privada y comprobación de unicidad al instalar |
| Historial público y suscripción Realtime existentes | Se conserva el evento público y su JSON. El cliente fusiona créditos autorizados por versión después de leer la jugada |
| Roles anon, authenticated y service_role | Sin SELECT directo en la tabla. RPC V5.9 solo para authenticated y verificación de identidad, consentimiento o mánager del partido |
| Box Score V5.7 con huella conocida | Validación de huella y RPC V5.9 separada. Sin reemplazar la función V5.7 |
| Motor con triggers de corredores, participación, knockout y mánager | La RPC llama al motor existente. El ensayo ejecuta los triggers contrastados de corredores, knockout, mánager, participación e inicio, además de recorridos con las definiciones desplegadas |
| Históricos sin créditos individuales | No hay backfill ni estimación individual |

El ensayo verifica bigint, bloqueo de una versión anterior, privacidad de la proyección por identidad, privacidad del JSON de eventos, permisos, perfiles, campañas y rollback completo. Una prueba adicional usa dos sesiones reales en el contenedor, comprueba la espera por el bloqueo y exige una sola jugada y un solo crédito. El error intencional de PostgreSQL comprueba que el workflow detecta fallos incluso cuando usa tee.

## Plan de instalación y reversión

1. Confirmar al instalar que las huellas, triggers y permisos coincidan con el ensayo de PostgreSQL 17.11 y que no haya una instalación V5.9 previa. Ensayar sustitución, posición, cambios de entrada, doble play, Deshacer y dos transacciones concurrentes. Verificar secuencias y partidos históricos.
2. Tras esa evidencia, solicitar autorización para el archivo exacto. Mantener las funciones de Flutter desactivadas. Ejecutar el candidato exacto dentro de su transacción con detención ante errores. En la misma sesión, antes de enviar el COMMIT final del archivo, verificar que las ocho RPC nuevas tienen EXECUTE solo para los roles previstos y que las cuatro tablas privadas tienen RLS y no conceden lectura directa a los roles de aplicación. Comparar recuentos agregados y secuencias de tablas existentes antes y después, además de la definición y ACL de Box Score V5.7. Ante cualquier diferencia, hacer ROLLBACK. No añadir cuentas de Backoffice sin autorización. Las campañas vigentes se proyectan a sesiones autenticadas y conservan sus límites de alcance.
3. Ante un fallo antes del COMMIT, hacer ROLLBACK. Para reversión posterior, desactivar primero las opciones Flutter y ejecutar la propuesta de reversión autorizada. Retira las RPC nuevas y conserva los datos privados bajo RLS, sin modificar eventos, partidas, secuencias ni objetos V5.7. Una reinstalación tras esa reversión necesitará reconciliar las tablas privadas conservadas.

## Riesgos residuales

- El contenedor usa filas sintéticas y una réplica de las dependencias necesarias para los casos ensayados. El piloto debe verificar en LAB la firma del acta, Realtime entre dos dispositivos y los permisos efectivos del Backoffice con cuentas de ensayo.
- Los históricos sin crédito individual siguen sin crédito. La reversión posterior conserva los créditos nuevos sin exposición directa. Conserva también los datos que ya se hayan escrito en las otras tablas privadas.
- La activación de funciones de cliente y la asignación de administradores de campañas se gestionan por separado. La instalación por sí sola no reemplaza la validación física de la APK.

## Huellas del paquete

- Candidato LAB: `371fe498b510f127b973b45daac5d8c8658513089e654c33a263638f59811835`.
- Reversión LAB: `0baf11364a52917cf90709c95b61d9557fb7371b6db935dc72f969b029b7f30f`.
- Ensayo ensamblado: `e30a0ae068f78a3cdc072568eff7da097c89cb8f24b7644f888e22f37ee2b814`.

## Solicitud única de instalación

Se solicita autorización expresa para instalar únicamente `SWL-V59-candidato-LAB.sql` del commit `bfb67e0d68f28d13f4d1f087186b558599c0df74` en el proyecto LAB `wgeziptdoabyicufnrfk`, con la huella del candidato indicada arriba. La comprobación de integridad debe limitarse a catálogo, permisos, recuentos agregados y secuencias. Ante cambios de metadatos o fallos de integridad se cancela la transacción. El archivo de reversión posterior se conserva como respaldo y requiere autorización independiente en caso de uso.

[Ensayo aprobado en PostgreSQL 17.11](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47094686060) · [SQL ensamblado, huellas y salidas](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47094686060/artifacts/15712786891).
