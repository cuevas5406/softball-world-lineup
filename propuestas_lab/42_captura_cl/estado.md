# Fase 2.2. Captura en preparación

Flutter ofrece un diálogo plegado para partidos habilitados y errores con
un corredor afectado. Las opciones desconocidas quedan sin valor. La
captura se envía en la misma petición RPC que la jugada. El Box Score del
mánager permite consultar y revisar evidencia. Guardar evidencia todavía
no modifica las CL.

## Inventario y reversión

La propuesta SQL agrega una columna de habilitación. Las filas existentes
reciben false; true sería el valor por defecto de las inserciones futuras.
Crea una tabla privada, activa RLS, retira permisos directos y crea un
validador privado y tres RPC nuevas. La captura llama a la RPC vigente de
error y agrega evidencia privada en la misma transacción. La revisión solo
inserta una revisión; no actualiza juegos, decisiones, estadísticas ni
eventos. El archivo no contiene DELETE, TRUNCATE ni DROP.

El lote bloquea la tabla, verifica la dependencia directa de su tipo,
toma huellas de las tres filas protegidas, ejecuta comprobaciones bajo
savepoint y compara el estado final de las tres filas excluyendo solo la
columna nueva. Las funciones existentes se preservan. Las RPC nuevas
rechazan la captura y revisión de los tres códigos protegidos. El
ROLLBACK final deshace todo incluso si las comprobaciones pasan.

## Pendiente antes de una migración instalable

- Motor que combine los hechos de toda la media entrada y genere
  cl_reconstruction individual y colectiva. La captura actual no guarda
  el orden alternativo del tercer out ni modela cambios de ocupación
  entre jugadas. Por sí sola no permite certificar CL.
- Captura y revisión de hechos alternativos para bola pasada. El lector
  vigente distingue bola pasada de lanzamiento descontrolado; esta
  propuesta no modifica la RPC de avance de corredor.
- Exponer la proyección validada al mánager y al fanático, con las mismas
  filas para PNG/PDF. El listado privado marca las revisiones afectadas
  por un UNDO_OUT posterior en la misma mitad y excluye las que apuntan
  directamente a una jugada anulada.
- Pruebas PostgreSQL con dos sesiones, mánager rival, fanático y anónimo;
  versión y revisión obsoletas, captura duplicada y fallo de la escritura
  auxiliar tras el registro de la jugada. Auditar dependencias transitivas
  y permisos efectivos. La matriz deportiva debe cubrir errores
  consecutivos, tercer out teórico, jugadas de tiempo, relevos, corredores
  emergentes, passed ball, lanzamiento descontrolado y anulaciones.
  Comparar historial, estadísticas y snapshots de partidos protegidos.
