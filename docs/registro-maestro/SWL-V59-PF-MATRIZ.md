# SWL V5.9 · Matriz de las 21 observaciones del piloto

Las marcas de las columnas son independientes. «Parcial» indica que existe código o evidencia para una parte. «Por definir» en SQL indica que el diseño puede requerir una propuesta nueva. La prueba física se refiere al corte posterior al piloto.

| PF | Incidencia | Corregida | Prueba automática | SQL pendiente | Física pendiente | Desarrollo pendiente |
|---|---|---|---|---|---|---|
| 01 | Registro y fichaje, DH y secundaria | Sí | PostgreSQL, reintento concurrente y reversión | Sí | Sí | — |
| 02 | Código SWL único e invitación WhatsApp | Sí | Widgets y flujo de solicitud y aprobación aislado | Sí | Sí | — |
| 03 | Agenda y Pizarra por estados | Parcial | Agenda, externos por vigencia y orden por programación en Pizarra | — | Sí | Fecha real cuando existe una fuente verificable |
| 04 | Mis alineaciones y recuperación en partido | Sí | Widget de Preparar partido carga la predeterminada y conserva el DH y los turnos 12 y 13; regresión SQL de plantillas | — | Sí | — |
| 05 | Roster oficial independiente | Sí | Regresiones de Flutter | — | Sí | — |
| 06 | Documento de identidad privado | Parcial | Cifrado, alcance y reversión en PostgreSQL 17.11 | Sí | Sí | Provisión de clave Vault y política de retención del propietario |
| 07 | Exportar roster para torneos | Parcial | Regresiones PDF y XLSX | Sí, propuesta 70 | Sí | Verificar imagen real del equipo y entrega por WhatsApp en Android |
| 08 | Estadios, GPS, mapa y revisión | Parcial | Ensayos 69, 71 y 72 de búsqueda, vínculo, fotos y permisos | Sí | Sí | Instalación autorizada, revisores y validación física |
| 09 | Instalación en tableta | Diagnóstico | Inspección de APK del piloto | — | Sí | Confirmar instalación con espacio suficiente |
| 10 | Notificaciones, sonido y centro | Parcial | Flutter, Kotlin, worker simulado y activación inmediata aislada | Sí, propuesta 77 | Sí | Medir latencia en LAB y sonido en Android |
| 11 | Visibilidad deportiva y proyección Fanático | Parcial | Proyección aislada, privacidad, alta y retiro; ciclo de vida Flutter aprobado | Sí, roster y alta | Sí | E2E integral con Fanático independiente y fichas sintéticas autorizadas |
| 12 | Publicidad fija | Parcial | Fanático y presencia Pelotero; CI aprobada | — | Sí | Verificar banner fijo Mánager/Pelotero, consentimiento y contacto |
| 13 | Diamante, créditos y reversión | Parcial | Flutter para selector y doble play; matriz de motor y Deshacer | Por definir para jugadas no cubiertas | Sí | PO automático en 67; cobertura SF en 76; ampliar validación de las jugadas restantes |
| 14 | Box Score y exportaciones | Parcial | Orden, exportación y paginación con fixtures | Por definir si faltan datos de origen | Sí | Revisar relevistas, precisión y reexportar partido del piloto |
| 15 | Acumulados y gráficos | Parcial | Regresión de datos oficiales e históricos incompletos añadida | Por definir para ampliar cobertura histórica | Sí | Completar cobertura y tasas defensivas cuando los datos lo permitan |
| 16 | Buscador directo | Sí | Widgets y regresiones de búsqueda y privacidad | Sí | Sí | — |
| 17 | Navegación horizontal | Sí | PageView de Mánager/Pelotero; regresión de límites y teclado de Fanático aprobada | — | Sí | Comprobar gestos en dispositivos y formularios |
| 18 | Rival externo | Parcial | Ensayo 73 y contrato aprobación aprobados | Sí, propuesta 73 | Sí | Cotejo e instalación autorizada |
| 19 | Backoffice web privado | Parcial | PostgreSQL 17.11 con 69 → 71 → 72 y campañas reales; tres suites JS | Candidata 75 | Sí | MFA de extremo a extremo y resto de ámbitos administrativos; portal actual de campañas y estadios |
| 20 | Eliminación controlada | Parcial | Flujo local; ensayos 74 de concurrencia, avisos y reversión aprobados | Candidata conjunta 74 para cancelación y avisos | Sí | Cotejo LAB y eliminación administrativa |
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
