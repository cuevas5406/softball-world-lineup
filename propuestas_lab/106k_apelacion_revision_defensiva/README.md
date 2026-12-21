# PF106-K — revisión defensiva de una apelación

Candidato NO ejecutado. Requiere autorización específica para ensayo PostgreSQL 17.11 aislado, únicamente loopback y datos sintéticos. No LAB ni producción.

- Depende de 106-A revisión 2, B–J. Cuatro modalidades: ordinaria, SF→AB, FC forzado, hit→FC. Conserva los outs ya contados y errores de equipo, permite redistribuir PO/A/E entre defensores previamente acreditados en la misma posición, contrastados con alineación actual. No acredita un defensor nuevo ni cambia el total E. No implica un cuarto PO.
- Guarda auditoría antes/después, invalida ruta antigua, mantiene evento original, proyecta desde créditos privados y deshace atómicamente. Mantiene alcance CL cero media de J y los rechazos de las propuestas anteriores.
- La interfaz de captura/invocación del nuevo RPC está pendiente; Flutter valida proyección de auditoría y preservación de estadísticas.
- Ensayo: cuatro modalidades, permisos, versión, identidad/posición, PO/E, proyección, historial, deriva y reversión. El ensayo no se ha ejecutado.

SHA-256:
- instalacion.sql: `d2648493d65c991719b541a22fdd55445982e1b0c3eb419db026d2955ea887c4`
- reversion.sql: `063a6eee39743f68861f6818048023ed8822eeb1a47915230bd6e52d73001b99`
- ensayo.py: `55f5d961c3523975dc1948a08e68e1d80be09f989e39f9f5f222967914628cdf`

## Revisión del arnés

Primer ensayo autorizado, run 50849120160: regresiones previas aprobadas, instalación K y comprobación de ACL/metadatos sin excepción, ejecución funcional interrumpida por AttributeError del fixture (`p105.fixture.home`). Reversión K no alcanzada. Corregida referencia `p104.p.home` ya definida en PF103 ampliado; SQL de instalación/reversión sin cambios. Requiere nuevo ensayo autorizado.
