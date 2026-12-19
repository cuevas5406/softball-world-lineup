# PF103 · Jugadas compuestas sin hit/error — candidata NO ejecutada

LAB: `wgeziptdoabyicufnrfk`, rama exclusiva `pruebas-de-V5.9`.
Fuente: catálogo 19/12/2026, PostgreSQL 17.11, 31 definiciones capturadas. Se preservan objetos y ACL existentes mediante huellas exactas y comparación de metadatos de función. Instalación/reversión independientes, una transacción cada una.

## Alcance candidato
- Acción nueva `COMPOUND_OUT` en RPC de créditos existente, clasificación derivada FC, DP, TP, BATTED_OUT; datos de adjudicación explícita: `safe_destinations` (origen 0 bateador, 1/2/3 corredor; destino 1..4), `retirements` cronológicos (source, at_base, kind FORCE/BEFORE_FIRST/TAG/CATCH), `runs_before_final_out` para tercer out de tiempo, `rbi`, `sacrifice_fly`.
- Bloqueo/versionado, mánager vigente, bateador en turno, identidades conocidas, todos los destinos, eliminación de fuerza por retiro posterior, orden de carreras de tiempo. Una jugada, una versión y un evento, sin aumentar H/E. Se reutiliza cierre reglamentario/pitcheo. La selección del fildeador cuenta PA/AB sin hit; una SF explícita cuenta PA/SF sin AB.
- Créditos existentes activos/privados, opcionalmente incompletos; PO no superior a outs. No se inventa RBI a partir de la ruta. Ajuste de proyecciones SQL de bateo manager y oficial, fuente Box Score de v57/v59, último out para corredor fantasma (nuevo evento revertido excluido) y Deshacer último out.
- Deshacer conserva el evento original y acredita UNDO_OUT; restaura bases, identidad, cursor, carreras, entrada y pitcheo. Requiere última versión, sin firmas ni decisiones pendientes. Reversión de instalación **bloqueada si existen eventos 103, incluso deshechos**: requeriría migración conservadora independiente; no borrar históricos.
- Límites deliberados: no se modelan apelación/retouche, interferencia, obstrucción, errores, hit con múltiples outs, tercer strike no retenido ni hit/error combinado; se exige adjudicación explícita de fuerza/toque, RBI y SF y se rechaza RBI en múltiples outs con fuerza. No se resuelve todavía evaluación exhaustiva de cargas limpias ni todos los casos de cierre por carrera ganadora. Las proyecciones Flutter, DP/TP defensivos acumulados, historial, Fantasma y menú todavía requieren adaptación y pruebas de integración. No publicar APK ni habilitar la jugada hasta verificar SQL, UI, CL y sincronización.

## Verificación
`python verificar_archivos.py`: control estático, 31 huellas originales y 7 pares exactos de funciones; **no ejecuta SQL**.
`ensayo.py`: candidato de ensayo PostgreSQL 17.11 sintético exclusivamente en 127.0.0.1 con esquema reutilizado PF55/PF102. Pendiente autorización, ejecución, ajustes de fixture y certificación. No representa todos los triggers de LAB. Probar casos FC/DP/TP, fuerza frente a tiempo, sacrificio, pitcheo, autorización, Deshacer, reversiones, y añadir concurrencia, proyección oficial y defensa completa antes de solicitar instalación LAB.

SHA-256 instalación: b0392311518398c90766de48d951723a73e3641fb7460a118a3ac310679aa720
SHA-256 reversión: f2c0a78587c3e6960eb972eda1d0ebdbff54f1629598ea55bb84fe3c685b3e03
