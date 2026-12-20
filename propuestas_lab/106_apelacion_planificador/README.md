# PF106-A — Candidato privado de conciliación de cuarto out

Estado: **borrador SQL no ensayado, no habilitado y no escribiente**. No instalar en LAB ni producción. Depende del corte exacto PF105, que a su vez depende de PF103/PF104. No hay RPC pública ni integración Flutter nueva.

Reglas WBSC Fast Pitch 2026–2029 1.2.5 y 1.2.6: https://static.wbsc.org/uploads/federations/0/cms/documents/b5f6e3da-619d-2aa4-0d25-2ec00549b45d.pdf . Se permite una apelación legal adicional que elimine una carrera; su ventana depende del árbitro y de hechos del terreno, no únicamente de la versión de la base de datos.

El planificador parte de la versión más reciente del partido, el evento COMPOUND_OUT y su snapshot PF103 anterior. Comprueba entrada terminada, marcador, identidades, carrera adjudicada, tipo de apelación, corredor superviviente y confirmación arbitral. Calcula carreras anuladas, CE cuando son conciliables, y cero PA/lanzamientos/outs adicionales de pitcheo. Las CE ambiguas se devuelven como null. La salida siempre incluye apply_allowed=false y requires_scoring_review=true. No decide H, SF, VB, CL, PO/A ni errores revisados. No admite tercera retirada, apelación al bateador-corredor, final de partido, cambios posteriores de versión, múltiples apelaciones, apelación tardía ni apelación de alineación; el rechazo es deliberado.

El planificador NO escribe la corrección: la futura operación deberá bloquear juego y versión, comprobar autorización deportiva y fallo arbitral, conservar evento original inmutable y su instantánea, conciliar marcador/entradas, Box Score, historia, acumulados, pitcheo, defensa y clasificación H/SF/VB, preservar turno y evitar IP extra, proyectar las revisiones y permitir Deshacer de la corrección antes de habilitarla. No usar un UNDO_OUT aislado ni duplicar PA como sustituto. La ventana física aún debe confirmarse por el anotador.

## Ensayo exclusivamente aislado (requiere autorización)
Instalar dependencias 103–105 verificadas y luego instalacion.sql. El arnés ensayo.py verifica nueve SHA-256, instala dependencias en PostgreSQL 17.11 loopback vacío, compara catálogo y diez tablas seleccionadas/secuencias, ejecuta pruebas.sql y crea tres jugadas del motor archivado PF103/PF104: atrapada y tiro, batazo mixto, y CE original ambigua. Comprueba identidad, marcador, versión, snapshot, denegación a roles ordinarios, ausencia de escrituras del planificador, Deshacer del evento original, regresión de casos PF105 y reversión de los dos helpers. Las secuencias de jugadas sintéticas avanzan aun con ROLLBACK y se comparan inmediatamente antes/después de DDL. No cubre concurrencia de una futura operación escribiente ni proyecciones de la corrección (no existen todavía). Sintaxis Python y nueve SHA-256 verificados offline. No se afirma que haya pasado PostgreSQL.

Arnés: commit 80c3977a141cb7b4b88df87cbf5db16a740a0dcb, SHA-256 `4cd1bce6a793d95b5b23af345285cfa69a430ecc6414f5223bdcfad1ae9db1da`. Uso offline: `python ensayo.py --verify-only`; ensayo autorizado: `python ensayo.py PUERTO` exclusivamente contra contenedor vacío `swl_v59_isolated`. No hay workflow automático de ensayo para PF106-A.

SHA-256 (archivos redactados, antes de ejecución):
- instalacion.sql: 03b4b91d2fb29af4202d3d301193530327e36d1cc3e4dc155d1fcca9c124e5d6
- reversion.sql: da7bac1ec84d83ecc6d069d550d863b85e4a8b0589c48ee3ba9a9450883d9d2e
- pruebas.sql: 3057b83d7953644aa6caa6d110c89bec555b972d881bae21108f8db8a5825e38
