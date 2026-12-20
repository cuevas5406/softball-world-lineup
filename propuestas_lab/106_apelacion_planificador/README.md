# PF106-A — Candidato privado de conciliación de cuarto out

Estado: **borrador SQL no ensayado, no habilitado y no escribiente**. No instalar en LAB ni producción. Depende del corte exacto PF105, que a su vez depende de PF103/PF104. No hay RPC pública ni integración Flutter nueva.

Reglas WBSC Fast Pitch 2026–2029 1.2.5 y 1.2.6: https://static.wbsc.org/uploads/federations/0/cms/documents/b5f6e3da-619d-2aa4-0d25-2ec00549b45d.pdf . Se permite una apelación legal adicional que elimine una carrera; su ventana depende del árbitro y de hechos del terreno, no únicamente de la versión de la base de datos.

El planificador parte de la versión más reciente del partido, el evento COMPOUND_OUT y su snapshot PF103 anterior. Comprueba entrada terminada, marcador, identidades, carrera adjudicada, tipo de apelación, corredor superviviente y confirmación arbitral. Calcula carreras anuladas, CE cuando son conciliables, y cero PA/lanzamientos/outs adicionales de pitcheo. Las CE ambiguas se devuelven como null. La salida siempre incluye apply_allowed=false y requires_scoring_review=true. No decide H, SF, VB, CL, PO/A ni errores revisados. No admite tercera retirada, apelación al bateador-corredor, final de partido, cambios posteriores de versión, múltiples apelaciones, apelación tardía ni apelación de alineación; el rechazo es deliberado.

El planificador NO escribe la corrección: la futura operación deberá bloquear juego y versión, comprobar autorización deportiva y fallo arbitral, conservar evento original inmutable y su instantánea, conciliar marcador/entradas, Box Score, historia, acumulados, pitcheo, defensa y clasificación H/SF/VB, preservar turno y evitar IP extra, proyectar las revisiones y permitir Deshacer de la corrección antes de habilitarla. No usar un UNDO_OUT aislado ni duplicar PA como sustituto. La ventana física aún debe confirmarse por el anotador.

## Ensayo exclusivamente aislado (requiere autorización)
Instalar dependencias 103–105 verificadas y luego instalacion.sql. El arnés ensayo.py verifica nueve SHA-256, instala dependencias en PostgreSQL 17.11 loopback vacío, compara catálogo y diez tablas seleccionadas/secuencias, ejecuta pruebas.sql y crea tres jugadas del motor archivado PF103/PF104: atrapada y tiro, batazo mixto, y CE original ambigua. Comprueba identidad, marcador, versión, snapshot, denegación a roles ordinarios, ausencia de escrituras del planificador, Deshacer del evento original, regresión de casos PF105 y reversión de los dos helpers. Las secuencias de jugadas sintéticas avanzan aun con ROLLBACK y se comparan inmediatamente antes/después de DDL. No cubre concurrencia de una futura operación escribiente ni proyecciones de la corrección (no existen todavía). Sintaxis Python y nueve SHA-256 verificados offline. No se afirma que haya pasado PostgreSQL.

Arnés: commit 3deaf7c6eff2c5e11116695eb518fb94c77075f2, SHA-256 `ee1e6fafd8425b16b805b49a4e70e8a4cee9a602f7f86d9b32a6f2c7796b5980`. Uso offline: `python ensayo.py --verify-only`; ensayo autorizado: `python ensayo.py PUERTO` exclusivamente contra contenedor vacío `swl_v59_isolated`. La primera ejecución autorizada quedó fijada en el corte original, no en r2.

SHA-256 (archivos redactados, antes de ejecución):
- instalacion.sql: a492fb266a4da40ff2bbcb0d91942e2e8bda0314ceb15168c0c841f2b96ab6e4
- reversion.sql: da7bac1ec84d83ecc6d069d550d863b85e4a8b0589c48ee3ba9a9450883d9d2e
- pruebas.sql: 3057b83d7953644aa6caa6d110c89bec555b972d881bae21108f8db8a5825e38

## Resultado del primer ensayo y r2

Ejecución [50567922175](https://github.com/cuevas5406/softball-world-lineup/actions/runs/50567922175), job 156032898232, artefacto 17342062449. Commit SQL original 07142ac3550f6283199784e48714421cd7b7078b y arnés original 80c3977a141cb7b4b88df87cbf5db16a740a0dcb, ambas huellas verificadas. PostgreSQL 17.11 loopback iniciado, dependencias preparadas, fallo de sintaxis durante instalación de PF106-A (comparación IS DISTINCT FROM con CASE en PL/pgSQL). No se alcanzó el COMMIT de 106-A, ni sus pruebas de comportamiento ni reversión. Contenedor desechable, trap de parada; sin LAB ni producción. r2 es el mismo planificador privado con paréntesis de las dos expresiones CASE del marcador y actualización de su hash en el arnés. Corte inmutable SQL y arnés r2 `3deaf7c6eff2c5e11116695eb518fb94c77075f2`. Sintaxis Python verificada, contenido remoto cotejado, no ejecutado. **Requiere nueva autorización específica; no se modifica ni se reutiliza la autorización del corte original.**
