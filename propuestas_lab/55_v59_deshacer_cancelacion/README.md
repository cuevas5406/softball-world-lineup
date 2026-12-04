# V5.9 LAB · Deshacer doble play tras decisiones de cancelación

Candidato para revisión. Referencia Flutter `3e77807`. Proyecto previsto `wgeziptdoabyicufnrfk`. Los partidos SWL-192233 y SWL-044847 se reservan para verificación de solo lectura tras una autorización expresa.

## Causa y alcance

`public.swl_v57_cancel_game(uuid,bigint,text)` actualiza la versión del partido y registra la decisión en `swl_v57_cancel_decisions`. Solicitar o rechazar una cancelación no genera jugada deportiva. `public.swl_v57_undo_last_out(uuid,bigint)` buscaba exclusivamente un evento en la versión actual. Si el doble play cerraba una mitad, también podía rechazar al anotador anterior por no estar al bate en la mitad nueva. El auxiliar `swl_private.v57_undo_dp` consultaba el snapshot y el crédito del lanzador usando esa misma versión.

La transacción reemplaza únicamente los cuerpos de la RPC y su auxiliar. Conserva la firma, el propietario, las ACL, el contexto de ejecución y la ruta de OUT simple. Conserva el bloqueo de fila y exige la versión actual enviada por el cliente. Solo admite saltar versiones con auditoría de solicitud o rechazo de cancelación, una por versión, sin eventos deportivos, cambios de lanzador, registros de pitcheo ni decisiones de cierre en el intervalo. Se mantienen los controles del anotador original, el permiso vigente del equipo, los estados válidos, las firmas y el bloqueo por decisión de KO pendiente. Una solicitud aún pendiente se conserva y sus respuestas deben usar la versión nueva.

Restaura la jugada por la versión original del DP. El evento `UNDO_OUT` guarda la versión original en `reverts_version` y la versión preoperación en `previous_version`. V5.9 deja de proyectar los créditos defensivos revertidos, conservando su registro privado y el evento original. La corrección no borra auditoría administrativa ni actualiza filas durante la instalación.

## Ensayo aislado

PostgreSQL 17.11, base sintética vacía `swl_v59_isolated`, sin conexión a LAB. El ensayo emplea la instalación V5.9 versionada, los cuerpos del motor y la definición de cancelación del repositorio.

Reproducción en una instancia desechable en loopback con usuario `postgres`, una base vacía con ese nombre y Psycopg 3 disponible. Desde la raíz, ejecutar `python3 propuestas_lab/55_v59_deshacer_cancelacion/ensayo.py PUERTO_LOCAL`. El script instala fixtures y deja la evidencia de la carrera concurrente en esa base desechable.

- Línea base V5.9 aprobada. Se reprodujeron `ONLY_LAST_SIMPLE_OUT_CAN_BE_UNDONE` y, tras cerrar la mitad, `NOT_BATTING_MANAGER` con los cuerpos anteriores.
- Deshacer inmediato, tras solicitud pendiente y tras rechazo aprobados. Se comprobó el paso de alta a baja y el de baja de segunda a alta de tercera. Se verificó la restauración exacta de corredores, conteo, outs, carreras, parciales, turno e identidad de corredores. Se retiraron los dos outs del registro de pitcheo del DP y sus créditos defensivos dejaron de proyectarse.
- Se rechazaron versión obsoleta, hueco de auditoría, error defensivo deportivo posterior, cancelación aceptada, rival, tercero y anotador con permiso revocado. Un acto de cancelación con versión anterior al Deshacer también se rechazó.
- Dos conexiones reales. La segunda esperó el bloqueo de fila y fue rechazada por versión obsoleta tras la primera confirmación. Quedó una reversión.
- Rollback previo al commit y reversión posterior aprobados. Se conservaron OID, propietario, permisos y configuración de ambas funciones. La reversión posterior conservó la auditoría de cancelación, la jugada corregida y los créditos privados.

## Instalación y reversión, sujetas a autorización

1. Confirmar proyecto, commit y `SHA256SUMS`. Capturar definiciones, ACL y huellas de solo lectura de ambos partidos de referencia y sus datos relacionados antes de aplicar.
2. Ejecutar únicamente la transacción aprobada como un lote en una sola sesión con detención inmediata ante error. Comprueba huellas de los cuerpos previos, la dependencia de cancelación y la existencia de la proyección defensiva. Ante un error, revertir la transacción. Confirmar después las nuevas huellas y que los partidos de referencia conservan sus datos.
3. Si se requiere volver atrás, usar el archivo de reversión con autorización independiente. Exige las huellas del parche y restaura los cuerpos anteriores de las dos funciones. Las jugadas deshechas legítimamente desde la instalación permanecen deshechas.
4. Flutter en `3e77807` todavía bloquea el botón cuando la versión del DP difiere. La habilitación de ese recorrido en cliente y su prueba física quedan para después de la validación del servidor. El servidor seguirá siendo la autoridad para decidir si el DP puede revertirse.
