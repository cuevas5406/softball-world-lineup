# Estabilización V5.8 para las pruebas de diciembre

Base `d438e0bc2fe2322accdbe2359c23e375119168f1`. El propietario confirmó la última corrección en Android.

## Agenda

[Propuesta de instalación LAB](../../propuestas_lab/51_agenda_v58/SWL-Agenda-Confirmada-instalacion-LAB.sql). SHA-256 `e55a6bb75a703d5bc00c729ec57637f59c66d8b10097f72404af095242418343`. Proyecto LAB `wgeziptdoabyicufnrfk`. La autorización debe identificar archivo, commit y huella. Esta entrega no ejecuta SQL.

La RPC devuelve una proyección de solo lectura con los aceptados que aún no tienen partido o cuyo partido sigue programado. El resultado incluye fecha y estadio. Se omiten el PIN, los contactos y los datos de la cuenta. Flutter limita los resultados visibles de Pelotero a los equipos identificados y aplica los filtros vigentes en Fanático. Mánager conserva su fuente de trabajo. Una RPC ausente se distingue de una agenda vacía.

Validar tras autorización en un entorno de prueba. Incluir un aceptado sin partido y uno con partido programado. Excluir un pendiente, un rechazado, un cancelado y un juego iniciado o finalizado. Confirmar que la cuenta autenticada puede leer la proyección y el rol anónimo carece de permiso. El archivo incluye controles previos al COMMIT y no contiene DML, reinicios de secuencias ni cambios en datos históricos.

## Estadísticas y evidencia

| Área | Contraste | Alcance |
| --- | --- | --- |
| Bateo | El acumulado reutiliza la línea de bateo del Box Score. La regresión comprueba hits, turnos oficiales y AVE. | Prueba con fixture. La evidencia histórica publicada para SWL-0019 se concentra en pitcheo. |
| Pitcheo | Comparación de IP, ERA, WHIP y BF con la línea individual de Box Score. La auditoría anterior documenta por partido los mínimos de CL y la incertidumbre. | [Pitcheo histórico](SWL-EVIDENCIA-PITCHEO-0019.md) · [Auditoría de CL](SWL-AUDITORIA-CL-0019.md) |
| Defensa | Conteo individual de partidos con posición acreditada y verificación de errores colectivos contra la línea del juego. El perfil conserva PO, asistencias y errores individuales como desconocidos sin evidencia. | Prueba con fixture y revisión del código. |

La regresión también verifica que un UUID ajeno no hereda la participación ni los créditos del equipo. Conservar los resultados históricos ya auditados y volver a contrastar el bateo y la defensa de SWL-0019 con los Box Score de Android para cerrar la auditoría física.

## Pruebas generales

- Mánager: cambiar de equipo y de rol, contrastar retos y agenda, abrir pizarra y comprobar que un partido real de prueba mantiene los permisos de anotación.
- Pelotero: confirmar navegación, filtros, historial por UUID y equipo, apertura del Box Score y tarjeta con foto o iniciales.
- Fanático: comprobar próximos, activos, resultados y favoritos, y abrir pizarra en solo lectura.
- WhatsApp: las pruebas automatizadas comprueban la vista previa de la tarjeta con período y equipo, y la generación de PNG/PDF del Box Score. Registrar también el archivo recibido por WhatsApp y revisar logo y legibilidad en Android. Esta entrega no realiza un envío externo.
