# PF104 — candidato de persistencia de batazos mixtos (V5.9 LAB)

**NO EJECUTADO.** Requiere PF103 instalada y verificada primero, exactamente la versión ensayada; autorización específica antes de cualquier ensayo PostgreSQL y otra autorización para LAB. No producción, no APK intermedia.

## Archivos inmutables de este corte

- instalacion.sql — SHA-256 `313b401339808efbdcf63f6b96a2655c6794043535ae002620dda7b76237b1c7`
- reversion.sql — SHA-256 `b078be38d5ea58b9e019742ab0ea9a582bee699abf6c9aa49bbb63528bdfbb6e`
- verificar_estatico.py — verifica 8 huellas de origen y destino y 8 reversiones exactas; no usa PostgreSQL.

## Alcance deliberadamente limitado

Acción privada por el RPC autenticado **MIXED_BATTED**, reutilizando evento COMPOUND_OUT con play_kind=MIXED_BATTED. Una PA/VB, hit acreditado 0–3 separado del destino final, 0–1 out, 0–1 error oficial confirmado por crédito de defensor activo. Al menos un error o hit con out. No concede hit por una fuerza real o error que evitó fuerza; las CE tienen orígenes explícitos y no incluyen carrera exclusivamente por error. Retiro por toque, fuerza o antes de primera (sin atrapada); aplica reglas de tercer out de PF103. Conserva estadísticas de pitcheo (H/IP), marcador H/E y carrera por equipo, fuentes de Box Score, bateo oficial y Deshacer incluyendo H/E/IP. No deduce carreras limpias ni responsabilidad del pitcher; el cliente actual necesita integración de proyecciones antes de activar.

La acción no se acepta a través de la ruta legacy; marcador interno mixed y errors_added se obtienen del wrapper, no del cliente. Los créditos PO/A siguen formato de 103: el límite de un out permite mantener una asistencia por defensor sin perder multiplicidad. No cubre todavía múltiples outs con error, múltiples errores, HR, apelación, tercer strike no retenido, obstrucciones, interferencias o SF mixto.

Instalación/reversión: transacción única con lock_timeout de 5 s y bloqueo exclusivo breve de las tablas de partidos y eventos; **ventana de mantenimiento sin anotadores activos** es necesaria. Se verifican cuerpos exactos y metadatos completos de pg_proc (incluye dueño, ACL, security definer, search_path). No se introducen nuevos grants ni tablas; la instantánea PF103 permite reversión de la jugada. Reversión de migración rechaza cualquier evento MIXED_BATTED histórico, incluso deshecho; en ese caso se necesita procedimiento de compatibilidad hacia adelante, no eliminación de datos.

## Ensayo aislado requerido

1. PostgreSQL 17.11 desechable sin credenciales LAB: reconstruir fixture PF103 e instalar PF103 exactamente; fotografiar ACL, tablas y secuencias.
2. Ensayar PF104 sobre fixture, definir roles y mánager al bate; rechazar anónimo, visitante sin permiso, versión obsoleta, bateador equivocado, defensor no activo y campos internos enviados por cliente.
3. Sencillo + error, avance adicional; doble + error; hit + toque, error + out sin H; H=0/1, E=0/1, IP=0/1, PA/VB, CE, movimientos e identidades; carrera de tiempo con 2 outs, fuerza terminal sin carrera.
4. Rechazar crédito de hit con fuerza, doble conteo de RBI, RBI y error-only coincidentes, más de un out/error y destinos duplicados.
5. Verificar H/2B/3B/RBI y PO/A/E en proyecciones privadas y oficiales, auditoría, versión única concurrente, turno y Realtime sintético; Deshacer debe restaurar exactamente marcador H/E/C, bases, turno, IP/H y estado; excluir evento de acumulados sin borrar historial.
6. Verificar regresión 103 FC/DP/TP/SF/undo, posiciones y corredor fantasma: jugada mixta sin out no puede ser último retirado.
7. Reversión exacta en fixture sin evento mixto histórico; rechazo si hay uno incluso deshecho. Destruir entorno.
8. No implementar/activar en cliente hasta completar los ensayos; Box Score e historial Flutter aún requieren interpretación MIXED_BATTED y CL indeterminada si evidencia insuficiente.

No se ha ejecutado ninguna sentencia SQL. La verificación estática no equivale a comprobación de sintaxis PL/pgSQL ni prueba transaccional.
