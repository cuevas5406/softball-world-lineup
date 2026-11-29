# Fase 2.6 · Integración con las definiciones reales de LAB

Base de código `80b65abc77be3fa7323370028e0e1230952ade8b`. Proyecto de lectura `wgeziptdoabyicufnrfk`, PostgreSQL 17.11. Entorno desechable PostgreSQL 17.12. La restauración usó definiciones de catálogo obtenidas mediante SELECT, sin exportar registros personales. Se restauraron 30 tablas, 91 funciones, 162 restricciones, 28 índices independientes, 9 triggers y 18 políticas, además de propietarios, secuencias, roles, membresías y privilegios por defecto pertinentes. Se incluyó `auth.users` y sus funciones de identidad. Quedaron fuera las capas administradas ajenas a esta ruta (servicios HTTP de Supabase, emisión de JWT, Storage, Realtime y trabajos programados). Las cuentas y juegos en ese servidor fueron creados para las pruebas. Las RPC deportivas se ejecutaron con sus definiciones y dependencias vigentes.

## Resultados

| N.º | Comprobación | Resultado |
| --- | --- | --- |
| 1 | Transacción de instalación cerrada con ROLLBACK en el clúster local | Datos y esquema intactos |
| 2 | Alteración deliberada de un partido protegido de prueba antes del control final | `CL_PROTECTED_GAME_CHANGED`, rollback completo |
| 3 | Dos conexiones PostgreSQL, mismo juego y revisión | Bloqueo observado con `pg_blocking_pids`, solo una revisión persistida, la segunda recibió `40001 CL_REVIEW_STALE` |
| 4 | Edición de evidencia por rival, pelotero, fanático, cuenta ajena y anónimo | Los cinco intentos rechazados con `42501` |
| 5 | Box Score oficial y evidencia versionada por rol | Misma proyección para los cinco actores autenticados, sin teléfono ni autor de jugada. Anónimo rechazado con `42501` |
| 6 | Error defensivo, pitcher acreditado y revisión posterior | El equipo defensor recibió un error, el evento conservó el pitcher y la revisión avanzó de 1 a 2 sin cambiar el estado deportivo |
| 7 | Instalación del archivo exacto, con COMMIT local | Los históricos de prueba quedaron con captura deshabilitada. Historias, snapshots, alineaciones, turnos, lanzamientos y otros registros permanecieron iguales |
| 8 | Dos hits y bola pasada que anotó a un corredor | Dos hits por la RPC deportiva y un movimiento de tercera a home, con marcador y evidencia alternativa correctos |
| 9 | Lanzamiento descontrolado por la ruta deportiva original | La causa se conservó y no apareció como evidencia de bola pasada |

Esta fase conserva las 218 pruebas Flutter aprobadas en el commit base. Se volvieron a ejecutar 79 contratos Python y aprobaron los 79. El código Flutter no cambió.

## Integridad real en LAB

Dos lecturas de catálogo y agregados, antes y después de preparar la instalación, produjeron los mismos recuentos y huellas por partido y por conjunto relacionado.

| Partido | Versión | Eventos | Snapshots | Alineaciones | Turnos | Lanzamientos |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| SWL-001542 | 55 | 39 | 0 | 2 | 2 | 39 |
| SWL-280507 | 62 | 58 | 2 | 2 | 2 | 56 |
| SWL-378859 | 61 | 55 | 2 | 2 | 2 | 46 |

También se compararon relevos, identidad de corredores, decisiones de partidos, cancelación, auditoría de knockout y participación. No se copiaron esos registros al repositorio. La prueba de instalación se hizo con filas locales ficticias compatibles con las restricciones reales. La comparación de huellas en LAB fue exclusivamente de lectura.

## Instalación y rollback

Archivo `SWL-Carreras-Limpias-transaccion-LAB.sql`. SHA-256 `fe7e91516037422364f38daa893948465933b5843e5d41f74e7adf7951bab469`.

1. Tras recibir autorización específica, confirmar el ref de LAB y el SHA-256. Guardar fuera del repositorio un respaldo de esquema y la definición y ACL originales de `swl_v57_spectator_box_source(uuid)`. Capturar huellas de los registros protegidos.
2. Ejecutar el archivo exacto como `postgres`, en una sesión que detenga la ejecución al primer error (por ejemplo, con `psql -v ON_ERROR_STOP=1 -f archivo.sql`). El archivo toma un bloqueo exclusivo sobre los partidos con un límite de espera de cinco segundos, verifica cinco definiciones fuente y comprueba que los históricos estén presentes.
3. El archivo contiene una sola transacción. Revierte su punto de guardado de pruebas y vuelve a comparar toda la información protegida antes del COMMIT. Cualquier error deja la transacción abortada. Cerrar la conexión o emitir ROLLBACK en esa sesión si el cliente la conserva abierta. Verificar huellas y ausencia de objetos nuevos antes de reintentar.
4. Si después de un COMMIT se requiere retirar la función, preparar y autorizar una intervención separada. Desactivar la captura en la configuración de los partidos nuevos, restaurar la proyección espectadora desde el respaldo y preservar las tablas de auditoría y evidencia ya capturada. Un ROLLBACK de sesión solo aplica mientras la transacción siga abierta.

### Inventario

- Bloqueo de `public.swl_live_games` y objetos temporales `pg_temp.swl_cl_protected` (eliminado automáticamente) y `pg_temp.swl_cl_protected_related` (DROP VIEW explícito).
- Dos ALTER sobre `swl_live_games.swl_cl_capture_enabled`: filas anteriores reciben `false` y las nuevas tienen `true` por defecto. Los juegos protegidos también quedan excluidos explícitamente en las RPC de captura.
- Dos tablas privadas nuevas, `v57_cl_capture` y `v57_cl_destinations`, con claves, restricciones, RLS y revocación de acceso directo. Dos funciones privadas de validación y dependencias.
- Seis RPC públicas nuevas de captura, consulta y revisión, con revocación de ejecución para PUBLIC y anon y concesión a authenticated. Las revisiones de escritura validan al mánager, la versión deportiva y la revisión anterior. Sus INSERT se ejecutan al llamar la RPC, no durante la instalación.
- Reemplazo del cuerpo de `swl_v57_spectator_box_source(uuid)` conservando firma y ACL de la instalación. Exposición de la bandera y destinos deportivos pertinentes. No hay DELETE, TRUNCATE ni UPDATE de datos deportivos en el archivo de instalación.

## Reproducción

El ejecutor `prueba_integracion_lab.mjs` acepta un SQL de esquema sin datos, compatible con PostgreSQL 17, con los roles, ACL, restricciones, RLS y dependencias usados por las RPC. Instalar `embedded-postgres@17.12.0-beta.19` en un directorio temporal y copiar allí el ejecutor y la migración. Ejecutar `node prueba_integracion_lab.mjs /ruta/al/esquema.sql`. El clúster se crea y elimina localmente. La exportación de catálogo utilizada en esta prueba permanece fuera del repositorio. Para recrearla, un operador con acceso de lectura puede exportar `public`, `swl_private`, `auth.users` y las funciones de identidad desde el catálogo o partir de un respaldo `pg_dump --schema-only` sin filas, complementado por los roles y membresías sin contraseñas. La restauración debe mantener las ACL y los propietarios. En un clúster con la pila administrada emulada por Supabase local, las extensiones administradas se obtienen de esa pila.
