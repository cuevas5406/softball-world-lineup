# Propuesta 83 · Anotación básica y roster oficial

Candidata para Supabase LAB `wgeziptdoabyicufnrfk`. Instalar y revertir solo con autorizaciones separadas. Ninguna transacción modifica datos existentes ni sustituye RPC instaladas. La reversión retira las dos RPC nuevas y conserva los datos registrados.

- La anotación de BALL, STRIKE y OUT sin créditos usa la guardia de turno y el motor instalados en una transacción. El servidor devuelve la fila oficial después de finalizar el motor. La captura con créditos sigue invocando su RPC original. FOUL vuelve a usar la regla archivada en 11, con versión, permisos, turno e historial.
- El roster lee fichajes vigentes del equipo con autorización verificada en servidor y devuelve únicamente datos deportivos. La consulta no lee documentos privados.
- El cliente pasa de cinco solicitudes HTTP distribuidas en tres fases secuenciales a una solicitud normal de confirmación básica. Las tres consultas previas eran paralelas. El SDK conserva el límite de 12 segundos y la reconciliación ante respuesta incierta. Solo un error de RPC ausente habilita la ruta de compatibilidad.
- PostgreSQL 17.11 aislado verificó los dos cuerpos del motor cotejados, delegando las dependencias internas de anotación a una fixture sintética. Comprobó rechazo de otro mánager, una jugada ante dos solicitudes concurrentes de la misma versión, pizarra oficial, foul con dos strikes, roster por permiso y reversión que conserva la jugada. No se midieron tiempos de extremo a extremo en dispositivos reales.
- Antes de instalar, confirmar el SHA-256, las huellas de SWL-879360 y el resto de datos protegidos. Después, confirmar COMMIT independientemente y medir las fases desde un partido sintético nuevo. Conservar el despachador, cron, 66 suspendida y los datos del piloto.

Ver [huellas](SHA256.txt). Ejecutar el ensayo solo en PostgreSQL 17.11 local desechable con `python ensayo.py PUERTO` y una base vacía `swl_players_isolated`.
