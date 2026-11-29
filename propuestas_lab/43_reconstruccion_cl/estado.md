# Fase 2.3. Consumo de evidencia y avance por bola pasada

Se amplía la captura y se conecta la evidencia al cálculo compartido del
Box Score. Los dos perfiles consumen la misma evidencia versionada; PNG y
PDF reciben las filas de ese mismo modelo. La revisión nunca cambia la
identidad del pitcher que cargó con la carrera. Las anulaciones excluyen
la jugada objetivo y las revisiones invalidadas de esa mitad. Al elegir bola
pasada se registra automáticamente que, sin esa jugada, el corredor habría
permanecido en su base. Los lanzamientos descontrolados conservan su ruta.

La implementación clasifica la carrera cuando el dato alternativo del
corredor es concluyente y no hay conflicto de cronología o de avances
previos. Mantiene la incertidumbre en los casos que faltan. No reconstruye
todavía el recorrido alternativo completo entre jugadas que cambian bases.
Por ejemplo, si un corredor que anotó por bola pasada habría podido avanzar
por un doble posterior, todavía no se puede certificar su CL con este modelo.

## Inventario SQL

- ALTER TABLE con nueva columna; default false para filas existentes y
  true para futuras si el lote se instalara.
- CREATE TABLE privada para hechos por juego, jugada, revisión y actor.
  RLS habilitado, acceso directo revocado y RPC con capacidad limitada.
- RPC de error/bola pasada registran la jugada vigente y agregan evidencia
  dentro de la misma transacción. Revisar agrega una fila, sin modificar
  eventos ni estadísticas oficiales. La revisión depende de la versión
  deportiva y la revisión vigente bajo el bloqueo del partido.
- Se amplía la proyección pública con la habilitación y se agrega una RPC
  de lectura sin actor ni notas. Se excluyen los partidos protegidos.
- El lote verifica dependencias directas, roles básicos y huellas antes
  de devolver el control. Las pruebas incluidas revierten en un savepoint.
  El ROLLBACK final revierte también la instalación de este borrador.

## Bloqueos antes de autorizar una instalación

Completar el estado alternativo por corredor a lo largo de la mitad y la
representación de orden entre retiros y cruces, incluida reconstrucción del
relevista cuando parte de un estado alternativo distinto. Verificar con
fixtures de errores sucesivos, bola pasada seguida de batazo, dos outs
simultáneos, sustitución de corredor y deshacer, tanto antes como después
del tercer out teórico. La evidencia opcional ausente debe seguir sin
impedir una jugada.

En PostgreSQL queda por probar la carrera de dos sesiones bajo bloqueo
de partido, ACL de mánager rival/fanático/anónimo, rollback por error del
insert posterior a la RPC deportiva y comparación de historial y snapshots
protegidos. No solicitar autorización para ejecutar este borrador.

## Prueba aislada

prueba_aislada.mjs ejecuta el borrador completo en PGlite con un esquema
sintético mínimo. Requiere Node.js y el paquete @electric-sql/pglite.
Recibe como argumento la ruta al SQL. Comprueba que las validaciones
internas terminan y que el ROLLBACK final conserva las tres filas y revierte
la tabla y la RPC nuevas. El esquema no contiene las RPC deportivas de LAB:
la prueba no cubre su interacción, concurrencia real ni permisos por rol.
