# PF106-M · Carreras limpias retenidas: aplicación atómica

Candidato posterior a 106-L (ensayo aprobado 50951347039). No ejecutar sin autorización independiente ni instalar en LAB/producción.

- Sustituye exclusivamente el helper privado de apelación ordinaria (no forzada) de J, con la misma firma, metadatos y ACL. Bajo el bloqueo del partido invoca L, concilia versión, plan, marcador y carreras exactas. J conserva la ruta de media entrada sin carreras.
- Registra la certificación en el evento BASE_APPEAL, sin editar jugadas históricas ni filas de pitcheo. Publica únicamente versión, entrada, mitad, UUID deportivos de corredores y pitcher, y CL revisadas: no publica plan interno, actor ni snapshot.
- Ambas fuentes espectador v57/v59 conservan ACL y definición salvo la lista blanca de los dos campos de CL. Deshacer de K restaura el marcador anterior y anula la vigencia de la certificación por el evento UNDO_APPEAL, sin borrar el historial.
- Flutter verifica la certificación contra todas las jugadas efectivas y las filas de pitcheo de la mitad. Si falta evidencia, deja CL indeterminada; nunca adjudica por suposición. La bandera SWL_APPEAL_RETAINED_CL_ENABLED es falsa por defecto y requiere la habilitación de CL y apelaciones.
- Alcance L: mitad completa, un solo lanzador, cero errores, hits y outs sencillos previos, no sustituciones ni jugadas ambiguas, no reclasificación SF/H/FC, no apelación forzada. Otros casos permanecen bloqueados.
- Reversión estructural sólo sin historial M, aun si posteriormente se deshizo la apelación. Detiene cualquier divergencia del catálogo esperado.
- Ensayo propuesto: cadena L, instalación y reversión, conservación de datos y catálogo, apelación parcial con y sin HR previo, permisos, rechazo por errores y versión obsoleta, igualdad de fuentes v57/v59, Deshacer y bloqueo de reversión histórica.

No ejecución SQL en esta fase.
