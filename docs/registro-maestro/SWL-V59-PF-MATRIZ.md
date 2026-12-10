# SWL V5.9 · Matriz de las 21 observaciones del piloto

Las marcas de las columnas son independientes. «Sí» indica programación terminada para el alcance descrito en la fila. «Parcial» indica programación o evidencia incompleta. La prueba física se refiere al corte posterior al piloto.

| PF | Incidencia | Programación terminada | Prueba automática | SQL pendiente | Física pendiente | Condición de cierre |
|---|---|---|---|---|---|---|
| 01 | Registro y fichaje, DH y secundaria | Sí | PostgreSQL, reintento concurrente y reversión | Sí | Sí | — |
| 02 | Código SWL único e invitación WhatsApp | Sí | Widgets y flujo de solicitud y aprobación aislado | Sí | Sí | — |
| 03 | Agenda y Pizarra por estados | Sí | Clasificación y cronología con los datos disponibles | — | Sí | Validar Agenda del piloto. La fecha real histórica requiere fuente verificable. |
| 04 | Mis alineaciones y recuperación en partido | Sí | Widget de Preparar partido carga la predeterminada y conserva el DH y los turnos 12 y 13; regresión SQL de plantillas | — | Sí | — |
| 05 | Roster oficial independiente | Sí | Regresiones de Flutter | — | Sí | — |
| 06 | Documento de identidad privado | Sí, para registro y exportación consentida | Cifrado, alcance, sesión y reversión | 68 y 70 | Sí | Provisión autorizada de Vault y política de retención del propietario. |
| 07 | Exportar roster para torneos | Sí | Regresiones PDF y XLSX | 70 para documentos privados | Sí | Comprobar imagen del equipo y compartir por WhatsApp. |
| 08 | Estadios, GPS, mapa y revisión | Sí | 69, 71 y 72 en aislado | 69 → 71 → 72 | Sí | Autorizar instalación, designar revisores y verificar GPS/fotos. |
| 09 | Instalación en tableta | Diagnóstico | Inspección de APK del piloto | — | Sí | Confirmar instalación con espacio suficiente |
| 10 | Notificaciones, sonido y centro | Sí, candidata | Flutter, Kotlin, worker simulado y SQL 77 aislado | 77 y despliegue del mismo worker | Sí | Medir latencia en LAB y sonido en Android. |
| 11 | Visibilidad deportiva y proyección Fanático | Sí, para flujos ensayados | Proyección aislada, privacidad, alta y retiro | Roster y alta | Sí | Validar con Fanático independiente. |
| 12 | Publicidad fija | Sí | Fanático, Pelotero y Mánager en CI | — | Sí | Verificar banner, consentimiento y contacto. |
| 13 | Diamante, créditos y reversión | Parcial | Selector de PO, asistencias, error y SF; doble play y Deshacer aislados | 67 y 76 | Sí | Confirmar nuevos recorridos y cobertura reglamentaria. El registro parcial requiere confirmación explícita. |
| 14 | Box Score y exportaciones | Sí, para datos acreditados | Orden de lanzadores, exportación y conciliación de errores | — | Sí | Reexportar partido del piloto y comparar con el historial. |
| 15 | Acumulados y tasas | Parcial | Regresión de históricos incompletos y aparición defensiva | — | Sí | Tasas defensivas indeterminadas cuando falta evidencia de cobertura. |
| 16 | Buscador directo | Sí | Widgets y regresiones de búsqueda y privacidad | Sí | Sí | — |
| 17 | Navegación horizontal | Sí | PageView de Mánager/Pelotero; regresión de límites y teclado de Fanático aprobada | — | Sí | Comprobar gestos en dispositivos y formularios |
| 18 | Rival externo | Sí, candidata | Ensayo 73 y concurrencia aprobados | 73 | Sí | Cotejo e instalación autorizada. |
| 19 | Backoffice web privado | Parcial | Campañas, estadios, MFA aislado, retiro y auditoría | 75 y 78 | Sí | Validación integral en LAB y definición de cualquier ámbito original adicional. |
| 20 | Cancelación y retiro administrativo | Sí, para cancelados o rechazados sin partido vinculado | Concurrencia, avisos, MFA, restauración y auditoría | 74 y 78 | Sí | Autorizar instalación y designar operadores. Los partidos vinculados requieren política expresa de retiro. |
| 21 | Inicio 30 minutos antes | Sí | Umbral, invalidación, concurrencia y reversión | Sí | Sí | — |

El [dossier SQL](SWL-V59-PF-DOSSIER-AUTORIZACION.md) incluye la evidencia aislada y los archivos para autorización. Siguen aplazadas las pruebas físicas de cambio de cuenta, recuperación de contraseña, vinculación, vigencia de avisos, reprogramación y adelantos, portal, plantillas independientes, exportación de roster y estadios.

**PF-19.** Propuesta 75 ensayada con Auth sintético y las funciones archivadas reales de campañas y estadios. Se verificaron el bloqueo de rutas heredadas, permisos separados, fotos privadas, auditoría y restauración de ACL. La retirada de acceso móvil queda pendiente de la disponibilidad operativa del portal. GoTrue real y SDK JS aprobaron el flujo TOTP aislado. Sigue pendiente comprobar la integración con el catálogo y las cuentas de LAB después de la instalación autorizada.

**Corte de continuidad del 10 de diciembre de 2026.** En el commit base `cc03353`, CI ejecutó 318 pruebas Flutter con funciones activas, verificó la configuración defensiva desactivada y compiló el bundle interno. El análisis informó 70 hallazgos no bloqueantes y el paso de APK quedó omitido. Este corte protege el portal cuando la pestaña queda oculta o la consulta de permisos se estanca. Flutter comprueba el estado de segundo plano antes de mostrar resultados administrativos. Se ejecutaron 90 contratos Python, tres suites JavaScript, el despachador simulado y los ensayos PostgreSQL 17.11 de 55, 56, 57, 66, 67 y 69 a 75. El portal se empaquetó localmente con el SDK Supabase JS 2.120.0, el logo oficial y configuración de prueba. El dossier reúne las huellas y el estado de instalación.

**Validación posterior del corte e8bb15c.** CI aprobó Flutter, Python, el portal y PF-20 en PostgreSQL 17.11. En Chromium se verificó el arranque del paquete local y el retiro de datos privados. El ensayo real de TOTP en GoTrue descartable pasó con el servidor de permisos simulado. Se repitieron los ensayos 53 y 54 del motor, incluida la evidencia de DP avanzado, cierre desde jugada y reversión.

**PF-13.** Flutter permite seleccionar al jardinero corto (SF) y leer sus créditos. La propuesta 76 conserva la validación contra la alineación activa y amplía a diez defensores. El ensayo PostgreSQL 17.11 comprobó crédito SF en un DP que cambia la mitad, Deshacer, hit con out y reversión sin borrar créditos. [Propuesta y huellas](../../propuestas_lab/76_pf_defensa_sf/README.md).

**PF-14.** La pantalla y sus exportaciones comparten el orden de lanzadores por versión. El rol «Relevista» se muestra cuando existe constancia de entrada y la alineación actual no se usa para deducir el abridor de un histórico con varios lanzadores. Los casos sin evidencia conservan el rol indeterminado.

**PF-15.** La conciliación de hits oficiales ya no da por acreditada una línea de bateo si el historial carece de apariciones. Box Score y acumulados conservan el total oficial de hits y carreras cuando está disponible y muestran los turnos y el AVE como indeterminados en ese histórico. Las tasas defensivas siguen pendientes donde falta una cobertura íntegra de créditos.

**Regresión del corte 79aeed9.** CI aprobó 321 pruebas Flutter, 90 contratos Python y el bundle interno. Se verificaron tres suites del portal y el despachador simulado. PostgreSQL 17.11 aislado aprobó el motor deportivo archivado, las propuestas 55, 67 y 76, y la nueva transacción conjunta 74. Una carrera de dos conexiones con la propuesta 76 confirmó una jugada y un crédito SF, con rechazo de la versión obsoleta. La propuesta 74 conjunta cubre cancelación previa al partido y avisos. Sigue pendiente la eliminación administrativa. La compilación nativa de PF-10 se verifica por separado. [CI Flutter](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48552856438) · [CI SQL 74](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48552292160) · [CI Kotlin](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48552854552).

**PF-03, PF-06 y PF-10.** Agenda distingue externos próximos, vencidos y sin programación. El formulario de identidad borra el número al cambiar de cuenta o al ocultar la app e ignora respuestas de una sesión invalidada. La propuesta 77 activa el mismo despachador con un comprobante temporal de un solo uso. Aprobó la prueba SQL aislada con transporte simulado y la prueba JavaScript del worker. Pendientes autorización y validación en LAB, prueba física y, para PF-06, provisión de clave y política de retención del propietario.

**PF-13 a PF-15.** Los acumulados cuentan una aparición defensiva cuando hay un cambio de lanzador confirmado, incluso si el relevista salió y carece de créditos. Se descartan créditos históricos que contradicen el límite de un error por evento o combinan asistencia y error sin out acreditado al mismo jugador. Box Score avisa de cobertura incompleta también cuando los hits oficiales coinciden y el historial carece de turnos.

**Regresión del corte 296649d.** CI aprobó 324 pruebas Flutter, 90 contratos Python y el bundle interno, además de Kotlin y los ensayos del worker y de la propuesta 77 en el corte de notificaciones. La auditoría PostgreSQL aprobó sus ocho trabajos. También pasaron tres suites JavaScript del Backoffice. Se verificaron las huellas SQL de 66 a 77. [Flutter](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48564789539) · [Motor aislado](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48564092469) · [Notificaciones](https://github.com/cuevas5406/softball-world-lineup/actions/runs/48564093034).

**Pendientes del corte.** Las propuestas 76 y 77 esperan autorización e instalación. La 66 continúa suspendida. La latencia de entrega, el sonido, los escenarios de sesión en Android y la Agenda con datos del piloto requieren validación física. Siguen pendientes la eliminación administrativa, los ámbitos adicionales de PF-19 y la acreditación suficiente para tasas defensivas. La política de retención documental y la autorización de cambios en LAB corresponden al propietario.

**PF-19 y PF-20.** La candidata 78 añade al Backoffice un retiro reversible de retos cancelados o rechazados sin partido vinculado, con AAL2, confirmación del identificador, dos operadores distintos y auditoría. Los resultados oficiales y demás partidos vinculados están excluidos. PostgreSQL 17.11 aislado confirmó control de acceso, concurrencia, restauración y preservación. La operación requiere designar a los operadores y autorizar la instalación.

**PF-06 · Decisión de retención.** El propietario puede elegir conservación hasta retiro explícito, un plazo fijo desde la captura o vigencia vinculada al consentimiento con un plazo posterior definido. Cada opción requiere fijar el tratamiento de copias de respaldo, exportaciones consentidas y auditoría sin número de documento. Ninguna opción fue activada y la provisión de Vault queda por autorizar.

**Corte de conciliación y privacidad.** PF-19 expone en Backoffice las últimas decisiones de retiro para el reto consultado, con los mismos permisos y MFA de 78. PF-13 a PF-15 distinguen en Box Score y acumulados los errores atribuidos, los casos contradictorios y los totales oficiales ausentes. La coincidencia de errores no certifica la cobertura de outs ni asistencias. PF-06 vincula la exportación de roster a la sesión que la inició y desactiva la selección del número en el formulario. Las decisiones de retención y provisión de Vault siguen pendientes del propietario.
