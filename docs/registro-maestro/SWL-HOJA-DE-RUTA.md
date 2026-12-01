# Hoja de ruta de Softball World Lineup

## Completado

- V5.6 consolidó alineaciones, pizarra sincronizada y cierres reglamentarios.
- V5.7 cerró el bloque de anotación en vivo, elegibilidad, sustituciones, cambio de pitcher, cancelación conjunta, Fanático y Box Score separado.
- V5.8 incorporó perfiles y acumulados en Flutter. El COMMIT de LAB de roles y vinculación por código superó los controles de 29 tablas. [Registro de instalación](SWL-ESTADO-ACTUAL.md#registro-de-instalaciones-y-evidencia)

## Prioridad inmediata de V5.8

| Orden | Trabajo | Criterio de cierre |
| --- | --- | --- |
| 1 | Pitcheo acumulado de SWL-0019 | Partir de los juegos oficiales donde aparece como pitcher. Comparar UUID, representación, eventos y Box Score por partido con lo recibido por el perfil y con el agregador. Cubrir pitchers titulares y relevistas, IP, carreras y CL, carreras heredadas y ausencia real de datos. Registrar los partidos y los totales esperados. Preparar evidencia y pedir autorización específica si la corrección requiere escritura en LAB. |
| 2 | Rediseño del módulo Pelotero | Inicio, Estadísticas, Agenda, Mis equipos y Mi perfil funcionan como pantallas independientes desde la sesión existente. Navegación completa, estados vacíos, logos, historial y filtros que preservan identidad y representación. |
| 3 | Tarjetas y WhatsApp | Tarjetas de estadísticas y tarjeta deportiva compartible. Verificar el contenido recibido en WhatsApp y el Box Score oficial compartido. |
| 4 | Pruebas físicas consolidadas | Cerrar la matriz en el teléfono de Los Jodones y la tablet de Los 300 con versión, commit, juego, hora, resultado y evidencia. El propietario realiza la compilación por GitHub Actions. |

## Matriz física pendiente

| Escenario | Resultado esperado |
| --- | --- |
| Cambiar entre Mánager, Pelotero y Fanático | Misma sesión, ficha vinculada visible y permisos correctos por equipo. |
| Canjear código autorizado y volver a intentar | Se conserva el código público y la ficha original. Un segundo canje o un destinatario distinto no adquieren la identidad. Usar un fixture o una ficha de prueba autorizada. |
| Nombramiento temporal, vencimiento y recuperación | Límite de dos, permiso activo mientras corresponda y recuperación por el titular después del vencimiento. |
| Transferencia, renuncia o revocación con encuentro abierto | El saliente pierde solo la administración afectada, el sucesor recibe el control, ambos dispositivos refrescan los permisos y el sucesor puede continuar la anotación con el marcador y el historial previos. |
| Estadísticas y exportación | SWL-0019 coincide con la evidencia oficial de pitcheo. Validar filtros, Box Score, tarjeta y archivo recibido por WhatsApp. |
| Regresión deportiva | Contrastar DP/deshacer, cierre automático en el umbral reportado de 3.ª baja 16–1, extras con corredor en segunda y pizarra Fanático en vivo. Usar encuentros de prueba sin modificar juegos históricos. |

## Evolución aprobada después de V5.8

- **Competencias SWL dentro de Agenda.** Torneos y Copas con calendarios persistentes e invitaciones por código SWL. Los torneos suelen durar más y convocar a más equipos. Las copas suelen reunir pocos equipos y jugarse en un día, con formatos flexibles. Incluir liga, grupos y eliminación, posiciones, desempates configurables, historial y rankings por competencia.
- **Rankings, rivalidades y estadísticas acumuladas.** Reutilizar identidades, juegos oficiales, representación histórica y filtros. Los identificadores de competencia deben persistir para asociar juegos y estadísticas sin duplicarlas.
- **Comunidad, promociones, publicidad y Backoffice.** Módulos aprobados para definición posterior de alcance, permisos y datos.
- **Preparación del lanzamiento.** Pruebas en diciembre y publicación prevista a partir de enero, sujeta a cierre de validaciones y preparación de Google Play. Cualquier limpieza de datos de prueba requiere autorización explícita y debe preservar los datos oficiales.

Para retomar en otra conversación, leer primero el [estado actual](SWL-ESTADO-ACTUAL.md) y las [reglas y decisiones](SWL-REGLAS-Y-DECISIONES.md). Verificar la punta de la rama y registrar el nuevo resultado aquí al cerrar cada bloque.
