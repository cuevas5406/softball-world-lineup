# SWL V5.9 — Migración de LAB a Oficial (preparación, no instalación)

Alcance aprobado por el arquitecto: migrar el esquema realmente instalado de LAB; los únicos registros transferibles desde LAB son los estadios. No copiar equipos, jugadores, cuentas, identidades, partidos, estadísticas, premios, anuncios, auditorías, archivos de terceros, tokens, secretos, secuencias históricas ni configuraciones que apunten a LAB. No borrar los registros que ya existen en Oficial. No ejecutar ninguna instalación sin autorización específica ni iniciar V6.0.

## Línea base
Se verificó que los entornos no comparten el mismo esquema. La evidencia y los conteos detallados son privados; este repositorio público contiene únicamente el procedimiento, no datos, coordenadas, credenciales ni inventarios sensibles de los proyectos. La captura debe reconciliar los objetos realmente instalados en LAB contra Oficial.

## Fase A: extracción local privada

Ejecutar únicamente en un entorno autorizado con PostgreSQL 17 y credenciales LAB ya configuradas para lectura, TLS verify-full, fuera del repositorio. No compartir contraseñas en chat ni imprimir variables.

    bash capture-lab-schema.sh /ruta/privada/nueva-captura

La utilidad aborta en destinos no LAB y fuerza sesión de solo lectura. pg_dump guarda únicamente DDL de public y swl_private (sin valores de secuencias, sin datos ni blobs); los estadios se exportan por lista explícita de campos, sin vínculos con cuentas o equipos. La captura y su SQL de revisión permanecen fuera de Git. No cargar ningún artefacto sin inspeccionar las definiciones y referencias a credenciales/entornos; la comprobación del TOC es defensa adicional, no certificación de ausencia de secretos en cuerpos de funciones.

Los inventarios de schemas administrados no equivalen a restaurarlos. Recuperar solamente DDL personalizado de auth/storage, reconstruir roles mínimos y privilegios efectivos, extensiones requeridas, publicaciones y buckets mediante propuestas separadas. No copiar objetos de Storage, excepto una fotografía de estadio si se verifica autorización y contenido. No reutilizar funciones de prueba ni tareas cron activas de LAB.

## Fase B: candidata de instalación (pendiente de captura y revisión)

1. Inventariar y respaldar Oficial con permisos específicos; comparar las tablas existentes y definir migración no destructiva. No ejecutar un restore ciego sobre Oficial ni usar --clean.
2. Revisar y sanear el DDL contra la versión exacta de LAB. Resolver dependencias de extensiones, roles sin credenciales, grants/owner/RLS y coordinaciones auth/storage. Restaurar en PostgreSQL 17 aislado o Supabase aislado compatible. Comparar objetos y permisos efectivos; ninguna credencial o URL LAB puede resultar operativa.
3. Resolver el requisito team_id NOT NULL en swl_private.pf_stadium. Los registros importados deben ser independientes de equipos, los nuevos estadios propuestos por managers deben seguir exigiendo equipo legítimo. Propuesta: procedencia de catálogo explícita, permitir team_id nulo únicamente para el catálogo importado, impedir modificación mediante cliente y probar RPC de alta, búsqueda, edición, duplicados, revisión, fusión, fotografías y retos. No crear equipos ficticios. Mantener estados aprobados y pendientes; los pendientes no pueden publicarse hasta revisión. Validar conflicto con el estadio existente de Oficial antes de insertar.
4. Verificar las filas previstas con sus estados, campos geográficos y sin relaciones de origen; identificar la fotografía aprobada, revisar contenido y transferirla únicamente mediante un mecanismo autorizado y sin datos ajenos. Verificar controles de privacidad, deduplicación y coordenadas existentes. No inferir la titularidad de los registros previos de Oficial.
5. Ensayar transacciones, reversión, RLS/ACL, roles, Realtime, cálculos, API y Edge Functions con credenciales aisladas. Probar altas normales, exclusión de datos artificiales, y ausencia de cuentas, secretos y de relaciones de LAB. Reconciliar el resultado con el corte V5.9.0+20 y funciones realmente habilitadas, no instalar propuestas ensayadas pero no autorizadas.
6. Entregar DDL candidato y reversión, hashes, resultado de ensayo, plan de recuperación, listado de diferencias y alcance exacto para autorización independiente. Oficial queda intacto hasta ese punto. La firma oficial, Firebase, publicidad, privacidad/eliminación de cuenta y AAB se resuelven por sus puertas independientes.

Referencias: PostgreSQL 17 pg_dump: https://www.postgresql.org/docs/17/app-pgdump.html ; Supabase CLI: https://supabase.com/docs/reference/cli/introduction . El script usa herramientas PostgreSQL directamente, no acciones de restauración o migración automática.

**Estado:** procedimiento y controles de captura preparados; captura nativa completa, adaptación DDL y ensayo aislado aún pendientes. Los conteos provienen de consultas SELECT reales, no de un dump validado.
