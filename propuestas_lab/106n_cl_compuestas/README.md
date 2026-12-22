# PF106-N · Carreras limpias retenidas con jugadas compuestas previas

Candidato para SWL V5.9. Requiere autorización específica para ensayar en PostgreSQL 17.11 aislado por loopback con datos sintéticos.

Amplía el planificador privado de 106-L que consume 106-M. La media entrada cerrada puede incluir jugadas compuestas anteriores al tercer out, con uno o dos outs en la jugada y sin hits ni errores en ese evento. Esto cubre, por ejemplo, una carrera anotada en fly de sacrificio o en selección del fildeador antes de la jugada apelada. Una doble matanza anterior es elegible si la reconstrucción llega al tercer out en la jugada final y cumple los controles existentes.

- Reconstruye cada retiro, avance y anotación usando los corredores presentes y concilia el estado previo guardado por el motor PF103, los outs de pitcheo, la identidad de los retirados y el marcador. Un lanzamiento distinto, un corredor fantasma en ese estado, una versión faltante o evidencia contradictoria impiden la certificación.
- Reutiliza la aplicación transaccional, la proyección para mánager y fanático y Deshacer de 106-M. Conserva el formato de la certificación, el permiso del planificador y la bandera existente. Flutter comprueba los avances de los hits previos y las identidades de los retiros y carreras de cada compuesto anterior.
- Se conserva el alcance de un solo lanzador y cero errores del equipo a la defensiva. Los batazos mixtos, relevos, sustituciones, passed balls, correcciones previas, apelaciones forzadas y reclasificaciones de la jugada final quedan fuera de esta ampliación.
- La reversión devuelve el planificador a 106-L. Las certificaciones que 106-M ya haya guardado conservan su formato y su historial. Tanto instalar como revertir comprueba el cuerpo de la dependencia 106-M y que se preserven los metadatos del planificador.

El arnés cubre un sacrificio previo con carrera, una selección del fildeador previa con carrera, rechazo por ausencia del estado previo o retiro inconsistente, Box Score en ambas fuentes, Deshacer, preservación de datos y reversión. Los casos de Flutter incluyen un destino incompatible con la certificación. El ensayo SQL está pendiente.

## Huellas SHA-256

| Archivo | SHA-256 |
| --- | --- |
| `instalacion.sql` | `dafe9f29a6ae6276a7ad1a0bcc3d2bf42231a9b3436a5e4b35d0c67cdd664628` |
| `reversion.sql` | `32f53b3087fec80d5bc71c1ac9d2ad0963747d5ed618218ecf8f63794ec090e0` |
| `ensayo.py` | `93e9d0b0f12d2f00306a414002aa0346912d44d87e9f524e48fc9165e2b77aca` |
