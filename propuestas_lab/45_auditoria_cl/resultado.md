# Fase 2.6 · Auditoría de carreras limpias

Base publicada: `9d345c0f7bf6efa7edfbeeb0dea4898ce2ec5692`.

La reconstrucción conserva la incertidumbre cuando el mismo UUID tiene otra aparición y el resultado alternativo anterior ya está cerrado. La prueba de regresión comprueba que la segunda aparición no hereda la primera. Esta protección no distingue dos apariciones simultáneamente activas por un identificador propio de aparición.

El envoltorio de bola pasada llama con PERFORM a la RPC deportiva, cuya firma instalada devuelve void, y valida el evento de movimiento que produjo. La transacción conserva una copia de los partidos protegidos, sus eventos, snapshots, alineaciones, turnos y lanzamientos para comparar antes del cierre. Los partidos existentes quedan deshabilitados para la captura adicional.

## SQL de validación

SHA-256 de `transaccion_validacion.sql`: `a0beb76c0ce66f6a360ced1945249f68ed3f82429157b781f3dc92299052cf24`.

La transacción está diseñada para terminar en ROLLBACK. Contiene un bloqueo de la tabla de partidos, lecturas de integridad sobre el catálogo y tablas deportivas, y ALTER TABLE para añadir la bandera de captura y configurar su valor por defecto solo para filas futuras. Crea tablas privadas de captura y revisión con referencias y comprobaciones, activa RLS y configura permisos de tablas y funciones. Define funciones para validar y guardar evidencia, registrar bolas pasadas, consultar el Box Score y revisar destinos. Las funciones de escritura operan sobre evidencia privada. El envoltorio de bola pasada usa la RPC deportiva existente para registrar la jugada normal. La comprobación final aborta si cambia el estado protegido. Los escenarios se revierten a su punto de guardado, seguido de ROLLBACK de la instalación de validación.

Para reproducir la prueba local, instalar `embedded-postgres@17.12.0-beta.19` en un directorio temporal, copiar allí `prueba_dos_sesiones.mjs`, `esquema_sintetico.sql` y `transaccion_validacion.sql` y ejecutar `node prueba_dos_sesiones.mjs`. El ejecutor crea su propio servidor local, utiliza un puerto reservado para la prueba y destruye al final su clúster temporal. Para probar las RPC entre dos sesiones cambia el ROLLBACK final a COMMIT exclusivamente en memoria y en ese clúster.

| Verificación | Resultado |
| --- | --- |
| Contratos Python | 79 aprobados |
| PostgreSQL 17.12 local, transacción original | Aprobó validaciones internas y revirtió datos y esquema |
| PostgreSQL local, cambio deliberado de un partido protegido sintético | CL_PROTECTED_GAME_CHANGED y reversión completa |
| PostgreSQL local, dos sesiones | Bloqueo observado con pg_blocking_pids. Una revisión persistió. La segunda recibió CL_REVIEW_STALE (40001). Estado deportivo idéntico |
| PostgreSQL local, permisos | Anónimo y autenticado ajeno rechazados (42501) |

El esquema de prueba es sintético. La inspección de LAB anterior a la interrupción verificó la firma void de la RPC deportiva, el tipo JSONB de los snapshots y los recuentos de snapshots de los tres partidos protegidos (2, 0, 2). La definición completa exportable del esquema no está disponible en este espacio. Quedan pendientes la integración contra una copia del esquema real, el ejercicio del envoltorio con las RPC deportivas instaladas, las políticas efectivas diferenciadas por rol y la prueba de conservación con las estructuras reales. Este archivo no constituye una migración lista para instalar.
