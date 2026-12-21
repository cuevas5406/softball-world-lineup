# PF106-K — revisión defensiva de una apelación

Revisión 2 candidata NO ejecutada. Requiere autorización específica para ensayo PostgreSQL 17.11 aislado, únicamente loopback y datos sintéticos. No LAB ni producción.

- Depende de 106-A revisión 2, B–J. Cuatro modalidades: ordinaria, SF→AB, FC forzado, hit→FC. Conserva los outs ya contados y errores de equipo, permite redistribuir PO/A/E entre defensores previamente acreditados en la misma posición, contrastados con alineación actual. No acredita un defensor nuevo ni cambia el total E. No implica un cuarto PO.
- Guarda auditoría antes/después, invalida ruta antigua, mantiene evento original, proyecta desde créditos privados y deshace atómicamente. Mantiene alcance CL cero media de J y los rechazos de las propuestas anteriores.
- La interfaz de captura/invocación del nuevo RPC está pendiente; Flutter valida proyección de auditoría y preservación de estadísticas.
- Ensayo: cuatro modalidades, permisos, versión, identidad/posición, PO/E, proyección, historial, deriva y reversión. La revisión 2 no se ha ejecutado.

SHA-256:
- instalacion.sql: `df8782ec9684ebb74911b8653b4f847332e731ae33c01ed841b7590acffbe26b`
- reversion.sql: `063a6eee39743f68861f6818048023ed8822eeb1a47915230bd6e52d73001b99`
- ensayo.py: `c85c103fb0105e4ea8025e66a1177fcf00ac364f115a09a1fd32795f1eeccf54`

## Revisión del arnés

Primer ensayo autorizado, run 50849120160: regresiones previas aprobadas, instalación K y comprobación de ACL/metadatos sin excepción, ejecución funcional interrumpida por AttributeError del fixture (`p105.fixture.home`). Reversión K no alcanzada. Corregida referencia `p104.p.home` ya definida en PF103 ampliado; SQL de instalación/reversión sin cambios. Requiere nuevo ensayo autorizado.

## Revisión 2 de instalación

Segundo ensayo autorizado (50920149095): instalación y controles previos aprobados, arnés corregido alcanzó primera invocación; PostgreSQL rechazó referencia ambigua `id` (variable/columna). Sin pruebas K funcionales ni reversión completas. Renombrada variable a `v_player_id` y cualificadas columnas de tablas en la RPC. Se mantienen la lógica, firmas, permisos y SQL de reversión. Pendiente ensayo de la revisión 2 con nueva autorización.
