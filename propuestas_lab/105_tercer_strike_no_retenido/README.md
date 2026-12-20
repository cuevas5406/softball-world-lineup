# PF105 — Tercer strike no retenido (candidata NO ejecutada)

Dependencias exactas: PF103 y PF104, no instaladas en LAB por esta tarea. Parches de cinco cuerpos verificados por huella, sin tablas, ACL o roles nuevos. Requiere autorización independiente para ensayo PostgreSQL aislado y, después, autorización distinta para LAB. No producción.

- Instalación SHA-256: `474e5c8e42c1b5728a9680400fc2ef0a4917b9372cc55b072ecc2f3291529a4c`.
- Reversión SHA-256: `85814c5f4e724cff8fc87d076b9efd6275ebe0e06fa3f5b9fb76fac10c7098c3`.

Acción DROPPED_THIRD_STRIKE, evento COMPOUND_OUT con play_kind DROPPED_THIRD_STRIKE. Regla WBSC Fast Pitch 2026–2029, 5.1.46, 5.4.4(a)(ii), 5.6(a)(iii): dos strikes, primera desocupada o dos outs. Una PA/VB/K, cero H/CE/E, cero o un out real; fuerza, antes de 1B y toque; identidad, versión, turno, marcador, crédito K al pitcher y reversión atómica por PF103. Origen del avance adjudicado explícitamente (WILD_PITCH/PASSED_BALL/UNCATCHED), no deducido del recorrido. La defensa puede acreditar PO/A observados si existe out, sin PO automático al receptor. No supone que WP/PB sea un error.

No cubre todavía múltiples outs, avance cuando bateador no elegible, errores adicionales de tiros, estadísticas acumuladas de WP/PB, determinación de carreras limpias o crédito de lanzador heredado; requiere adaptación del cliente y conciliación de lanzamientos antes de activar. La reversión de instalación bloquea cualquier evento 105 histórico, incluso deshecho. Una sola transacción con lock_timeout y ventana sin anotadores; preserva metadatos. No autoriza ejecutarlo.

Fuente: https://static.wbsc.org/uploads/federations/8/cms/documents/e044bf0e-5318-23e3-9d48-32fda7d42482.pdf

## Ensayo pendiente

`ensayo.py` reutiliza PostgreSQL 17.11 loopback y fixture PF104. Cotejar casos WP/PB seguros, bases llenas con dos outs, tercera eliminación por fuerza/antes de primera y por toque con carrera de tiempo; bateo y pitcheo oficial, proyección, Deshacer, permisos, reversión exacta y rechazo con históricos; regresión PF104. Añadir dos sesiones simultáneas, evidencia real de columnas/trigger de lanzamiento, cierre reglamentario y RLS completo antes de instalación operativa. El script no es prueba aprobada hasta ejecutar y revisar evidencias.
