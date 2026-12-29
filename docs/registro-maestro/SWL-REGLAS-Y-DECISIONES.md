# Reglas y decisiones de Softball World Lineup

Decisiones vigentes recogidas al cierre del bloque de roles V5.8. El [estado actual](SWL-ESTADO-ACTUAL.md) distingue la implementación de su validación.

## Reglamento deportivo

- Se juegan seis entradas reglamentarias. Con empate se juegan extras. El corredor fantasma parte de segunda y el anotador puede usar el último out o elegir al pelotero.
- Súper knockout con ventaja de 15 o más en la tercera y knockout con ventaja de 10 o más en la cuarta. El equipo local conserva su turno cuando corresponda. Si el local alcanza el umbral en su turno reglamentario, se aplica el cierre automático.
- Al terminar la alta de la sexta, si el local va ganando, el juego se cierra automáticamente. El cierre acordado se habilita desde la quinta y requiere confirmación de ambos mánagers.
- El tercer out cambia la media entrada automáticamente. La anotación distingue sencillo, doble, triple, HR, BB, K, out, DP, sacrificio y error defensivo. Un error se carga a la defensa sin sumar hit. Un corredor retirado, incluido «Out en Home», no anota. Un tercer out forzado anula carreras de la jugada según la regla correspondiente.

## Pizarra, sincronización e historial

- Una pizarra oficial por encuentro. El mánager del equipo al bate anota y ambos dispositivos consultan el mismo estado oficial. El cambio de pitcher se permite al equipo que defiende.
- El historial muestra jugadas relevantes y agrupa por media entrada. Bolas y strikes del conteo se omiten de esa lista. Al pulsar una base se debe poder identificar al corredor.
- La actualización de la pizarra es silenciosa. «Actualizar pizarra» reconsulta estado, versión e historial ante una respuesta incierta.
- El DP ampliado admite seleccionar corredores retirados y validar destinos. Deshacer DP debe recuperar outs, bases, carreras, turno, media entrada, estadísticas e historial.
- La cancelación conjunta requiere solicitud y aceptación del otro mánager. Preserva el historial, libera participantes al cerrar, bloquea nuevas jugadas y excluye el encuentro de estadísticas oficiales. La vista Fanático refleja la cancelación.

## Alineaciones y sustituciones

- Seleccionar pelotero y después posición. Nueve titulares defensivos y bateadores 12.º y 13.º sin defensa según el formato acordado. P y DH explícitos, con opción de pitcher que batea. Registrar posición principal y secundaria mediante desplegable, incluido DH. El mánager puede asignar una posición defensiva distinta de la habitual.
- Editar el orden al bate en el flujo de alineación. Guardar borradores automáticamente, recuperar la edición, permitir corregir confirmadas y avisar al descartar. El local puede iniciar con ambas alineaciones confirmadas.
- Sustituir desde la pizarra en el turno oficial. Excluir por UUID a peloteros alineados. Un pelotero no puede representar a ambos equipos ni disputar dos partidos activos a la vez. Quien sale por sustitución conserva su vínculo con el encuentro hasta el cierre.
- Identificar conflictos por nombre, dorsal y código SWL. Distinguir rival u otro partido e indicar equipo y código de juego cuando sea visible. «Corregir mi alineación» permite reemplazar solo a los afectados y conserva orden, P y DH.
- Un pelotero tiene equipo raíz y puede reforzar otros equipos. Las reglas de disponibilidad y simultaneidad se aplican también a refuerzos.

## Identidad, roles y titularidad

- Una cuenta por persona y una ficha deportiva vinculada por cuenta. Identidad deportiva y cuenta tienen UUID propios. El código SWL de pelotero es permanente y consecutivo, con prefijo visible y ceros iniciales. Alta y canje son operaciones distintas. El canje consume la autorización vigente, conserva el código y verifica cuenta, correo confirmado y ficha en el servidor. El usuario introduce el código SWL en el flujo vigente. La compatibilidad con invitaciones anteriores corresponde al flujo legado.
- Mánager, Pelotero y Fanático son experiencias independientes dentro de la misma sesión. El acceso efectivo de mánager depende del nombramiento activo por equipo. Retirar ese rol conserva ficha, permisos de otros equipos y acceso deportivo legítimo.
- Máximo de dos mánagers activos por equipo. Se admiten nombramientos permanentes y temporales con vencimiento, invitación y aceptación, renuncia, revocación y transferencia de titularidad. El titular inicial se resuelve entre administradores activos, con prioridad al creador. La transferencia se hace efectiva al aceptar y preserva la autoría histórica.
- Los relevos de partidos abiertos actualizan la asignación administrativa conservando versión deportiva, tanteo e historial. La caducidad bloquea al temporal y el titular puede recuperar la asignación. Las decisiones deportivas pendientes o conflictos de representación pueden impedir el relevo.

## Estadísticas y experiencia

- Box Score independiente de Alineaciones y actualizado en vivo. Incluye titulares y sustitutos, seis columnas de entrada iniciales más las extras, encabezados fijos y lanzadores en orden de entrada. Distingue evidencia ausente de cero y muestra «Sin receptor asignado» cuando corresponde.
- Los acumulados usan partidos oficiales, representación histórica y conteos por UUID. Los totales de pitcheo respetan el pitcher responsable de corredores heredados. La captura de posición y errores colectivos es independiente de PO, asistencias y errores defensivos individuales, que requieren evidencia propia.
- Fanático tiene En vivo, Resultados y Favoritos; la pizarra es de solo lectura e incluye Jugadas, Alineaciones y Estadísticas. Mostrar logos, separar favoritos de equipos y peloteros, priorizar equipos favoritos, permitir filtros y destacar al bateador favorito.
- «Mi Equipo» y «Mis equipos» se gestionan por separado. Al pulsar el nombre se abre la administración de nombre, colores y logo. El logo admite galería, vista previa, cambio o retiro. Los campos de búsqueda completan el prefijo SWL para que baste ingresar el número.
- Mantener la identidad visual elegida con amarillo brillante, blanco, base negra o azul oscuro y rayas laterales rojas. Compartir Box Score y tarjeta deportiva por WhatsApp. El módulo Pelotero tendrá Inicio, Estadísticas, Agenda, Mis equipos y Mi perfil como pantallas independientes.

## Seguridad y protocolo de trabajo

- Implementar sobre el Flutter y SQL reales de la rama activa. Preservar V5.7 cerrada y producción. Google AI Studio solo entra en el flujo si el propietario lo solicita.
- Cambios en Supabase o ejecución SQL de escritura requieren autorización expresa. Verificar destino, rama, commit, archivo y SHA-256 autorizados. Las propuestas individuales que sirven de referencia a un archivo conjunto conservan ese carácter.
- Una transacción de instalación usa fixtures aislados con SAVEPOINT, controles de integridad antes de COMMIT y verificación posterior. Ante un fallo, ROLLBACK y detener la ejecución. Preservar partidos, estadísticas, identidades, códigos y secuencias. Mantener propietarios y permisos ajenos al cambio y excluir las secuencias internas de Auth del reinicio.
- Los permisos se aplican en el servidor. Comprobar RLS, permisos efectivos de RPC por rol y auditoría en operaciones de identidad y administración. Mantener datos privados fuera de páginas públicas y secretos fuera del repositorio.
- Pruebas en repositorio y PostgreSQL aislado según el cambio. Informar qué se ejecutó, qué pasó y qué queda por validar. El propietario compila APK mediante GitHub Actions. La documentación por sí sola no requiere compilación.


## V5.8 — Ficha deportiva de consulta rápida (aprobada 2026-12-01)
- Acceso desde pizarra de mánager y fanático, ambos equipos: bateador, pitcher, alineación, corredor e historial.
- Solo lectura, datos deportivos públicos, estadísticas oficiales acumuladas y del partido separadas; logros confirmados, sin inventar datos faltantes.
- Reutilizar cálculo existente, carga bajo demanda, cierre sin salir de pizarra; no interferir con anotación ni controles de corredores.
- Conservar turquesa de pestañas de pizarra según decisión del usuario.
- Agenda: mánager ve todos sus encuentros y retos; pelotero y fanático solo confirmados (incluso sin partido preparado), activos y resultados; excluir cancelados. No publicar PIN en próximos.
- Estado: ficha aprobada, no implementada; agenda en validación, SQL no instalado.

## Publicidad V5.8

- Un solo espacio bajo el historial de Jugadas, rotulado «Publicidad», con referencia 320 × 50 dp. Prioridad: patrocinador contratado y vigente, AdMob de prueba cuando la lectura oficial y el consentimiento lo permitan, promoción SWL como respaldo.
- Mientras el partido está en juego o permite anotación, el contenido del espacio es pasivo. Los enlaces de patrocinador y AdMob quedan limitados a resultados oficiales en lectura. Alineaciones, Box Score y paneles de control conservan su espacio.

## V5.9 en desarrollo

La rama `pruebas-de-V5.9` continúa desde `c8d205d`. [Auditoría, cambios y pendientes de V5.9](SWL-V59-AUDITORIA.md).


## Visibilidad deportiva oficial desde el registro

Los perfiles adultos con elegibilidad y autorización vigente verificadas se publican por defecto desde su registro. No se exige segunda autorización individual ni folio manual. La aplicación publica solo los datos de la ficha deportiva autorizados, protege los datos personales, respeta la reserva y los retiros y mantiene fuera de la proyección a menores y a perfiles sin evidencia suficiente. La excepción de las 34 fichas sintéticas es exclusiva de LAB y queda excluida de producción.


### Aclaración del arquitecto · 29/12/2026 — ficha deportiva y datos personales
- La foto deportiva, el nombre y apellido y los datos deportivos (código SWL, equipo, dorsal, posiciones, estadísticas, rankings y premios) forman la ficha pública de SWL. Usar la misma proyección autorizada en los roles de la app y Backoffice; no exigir un permiso manual individual adicional para cada premio o tarjeta una vez que el perfil deportivo y la foto estén autorizados desde el registro/edición. La foto sigue siendo opcional; iniciales si no hay una foto deportiva autorizada, si se retira o si no se puede cargar.
- Cédula, teléfono, correo, fecha de nacimiento, documentación y demás datos personales no forman parte de la ficha pública. La información documental para inscripción en copa/torneo se comparte exclusivamente con organizadores autorizados y para su finalidad, con consentimiento correspondiente y acceso restringido; no se publica en rankings ni redes.
- Conservar las reglas vigentes de elegibilidad adulta, acreditación, ocultamiento y revocación. Registrar desde el flujo normal la autorización informada de publicación deportiva y de la foto seleccionada; no utilizar automáticamente fotos privadas preexistentes sin esa autorización ni marcar ficticiamente a personas como verificadas. LAB sintético conserva su excepción ya definida y no se traslada a producción.
- Incidencia SWL-0019: foto de identidad privada existe, pero no existe acreditación ni foto deportiva aprobada; UUID y puesto 3 del MVP provisional coinciden. Se corrigieron los dos defectos del Backoffice en la proyección de identidad. Falta cerrar la integración de registro/edición y publicación autorizada de la foto con el contrato real, junto con validación de una foto de ensayo autorizada. No se autoriza con esta nota escritura SQL ni divulgación de fotos privadas o documentación.

- **Cierre técnico de foto deportiva LAB · 29/12/2026:** contrato independiente instalado y verificado, sin copia automática de fotos privadas; incluye autorización y retiro, rutas inmutables, firma temporal y cliente Flutter con re-encodificación de píxeles. 51 comprobaciones SQL aisladas, 516 pruebas Flutter con configuración LAB, 92 contratos Python, Backoffice con PNG de foto firmada en fixture Chromium. APK V5.9.0+15 firmada y actualización +14 → +15 aprobada en emulador; vista previa independiente publicada. Evidencias y enlaces en [foto deportiva V5.9](../../propuestas_lab/foto_deportiva_v59/README.md). Pendiente la prueba en dispositivo real con foto deportiva seleccionada de forma explícita por la cuenta sintética SWL-0019, verificación en Backoffice autenticado y retiro. No se modificó producción.


### Decisión del arquitecto · 29/12/2026 — una sola foto
- La prueba manual de publicación de fotografía deportiva en Backoffice fue confirmada por el arquitecto con captura de SWL-0019 en el MVP de bateo, puesto 3. No equivale a probar el retiro ni la unificación.
- El pelotero debe elegir una sola imagen, con un único botón «Cambiar foto». Una autorización informada permite mostrar esa misma imagen en perfil, fichas deportivas, rankings y premios. Se conservan la opción privada y el retiro sin borrar el perfil; las fotos anteriores privadas no se publican automáticamente. Las copias técnicas, si existen, no requieren una segunda selección del usuario.
- Candidata Flutter y propuesta SQL de actualización conjunta en `propuestas_lab/foto_deportiva_unificada_v59/`. La activación `SWL_UNIFIED_PHOTO_ENABLED` permanece deshabilitada hasta comprobar las dependencias, ensayar instalación/reversión y autorizar la instalación LAB; no se ejecutó SQL ni se generó otra APK. Las dos fotos existentes pueden unificarse eligiendo expresamente cuál conservar.

- **Validación Flutter de foto única (29/12):** [GitHub Actions 52540574993](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52540574993), commit `ac0a6aed5e1f47be12dcaa1428becfa3d46e798f`, éxito en análisis Flutter, suite consolidada por defecto, pruebas de fotografía, UI de perfil con flag unificado habilitado y contratos Python. No APK. El hub además impide mostrar el botón separado con la función activada. La candidata SQL incorpora invalidación de una proyección obsoleta cuando un cliente antiguo modifica la foto privada y revoca la publicación independiente; requiere coordinar su instalación con la nueva APK para no dejar un cliente +15 sin su acción antigua de foto. Las dos copias técnicas se generan de los mismos píxeles en el cliente oficial; el SQL no compara los bytes. El ensayo aislado preparado en `f4cf1caef7cb064c32b1c55e08bb2b5da1c9904d` utiliza las funciones originales de 28, 57 y 92 y verifica atomicidad, conflicto concurrente, retiro, elegibilidad, acceso ajeno, reversión y compatibilidad de cambio privado anterior. No ejecutado. Instalación SHA-256 `44e3affe583acf08f69a4bcafdc65d6f19e1d7d8a33d81f2b611ddc5bff5df4e`; reversión `6403f1fb1b9cdb0c22608b2b273017a404acdcf6d26de2f76c2f31dfd04e3ee5`. Pendiente autorización específica de ensayo, luego instalación LAB independiente y validación física. No se modificó LAB ni producción.

- **Ensayo SQL aislado de foto única aprobado (29/12):** GitHub Actions [52542353640](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52542353640), commit `bd7b056d80f5b46e616a7b2cefdecc8af0e07541`, PostgreSQL 17.12 y base exclusivamente sintética `swl_photo_fixture`. Ambas huellas SHA-256 coinciden con las anteriores; 29 comprobaciones PASS, incluidas actualización conjunta, rollback de referencias y bitácora, acceso de terceros/anon, permisos de RPC antigua, revocación pública conservando retrato, cliente anterior, elegibilidad, preservación de identidades/biografía, concurrencia real (conflicto 40001) y reversión preservando referencias. Primer intento 52542259662 rechazado por YAML antes de ejecutar SQL; corregido formato sin tocar SQL. No se ejecutó SQL en LAB operativo ni producción; la APK no se generó. La próxima instalación LAB debe ser autorizada independientemente y coordinada con la compilación consolidada y nueva prueba en dispositivo.

- **Instalación LAB autorizada (29/12):** proyecto exclusivo `wgeziptdoabyicufnrfk`, PostgreSQL 17.11; migración `swl_v59_foto_deportiva_unificada` aplicada correctamente con SHA-256 ensayado `44e3affe583acf08f69a4bcafdc65d6f19e1d7d8a33d81f2b611ddc5bff5df4e`. Existían las dependencias 28, 92 y foto deportiva con propietario postgres y search_path vacío; bucket privado JPEG 2 MiB. Diez huellas de contenido y conteos idénticas pre/post: 36 jugadores, 26 turnos, 630 eventos, 32 alineaciones, 27 partidos, 4 equipos, 3 objetos fotográficos, 0 retiros de foto, 1 identidad, 1 foto pública. RPC nueva autenticada; anónimo/service_role y publicación anterior independientes denegados; trigger activo; RLS y 8 políticas de foto conservadas. Prueba sin modificaciones con identidad sintética y ROLLBACK confirma ambas rutas. Advisor marca WARN SECURITY DEFINER ejecución autenticada intencional con verificación de titular/CAS; no es auditoría global. La antigua APK +15 no permite publicar otra foto independiente tras esta instalación. Compilación consolidada +16 activará `SWL_UNIFIED_PHOTO_ENABLED`; el titular debe confirmar cuál de sus dos imágenes anteriores conservar (no se publica automáticamente el retrato privado). Producción intacta.

- **APK LAB V5.9.0+16 consolidada, aprobada (29/12):** commit `2d02d0ee35b65125055de0942fdc4c6c6f9b61fe`, [GitHub Actions 52544176247](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52544176247) éxito. 518 pruebas Flutter de lanzamiento, 92 contratos Python, firma permanente, tamaño/recursos, arranque limpio y actualización +15 → +16 aprobados. SHA-256 APK `22baf6278a24e570618bd372db19adaa6cce2414baeb969bc7410ab5940d3034`. [APK](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52544176247/artifacts/18155656472), [ZIP fuentes y evidencia](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52544176247/artifacts/18154388182), [arranque Android](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52544176247/artifacts/18154299925). Pendiente únicamente prueba física de unificación de fotos preexistentes SWL-0019 desde «Cambiar foto», perfil y Backoffice (vista previa foto-deportiva-1b5f4c5), nueva selección una vez, retiro público sin borrar retrato y PNG. Las imágenes preexistentes se mantienen hasta que el titular elija cuál usar. No se modificó producción ni se inició V6.0.

- **Confirmación física del arquitecto · 29/12/2026:** después de recibir la APK LAB V5.9.0+16 con foto única activada, el arquitecto comunicó «Ready ya probé y funciona». Se registra conformidad de la prueba manual de la corrección de foto única. No se presume que haya probado individualmente todos los escenarios de retiro, PNG u otros módulos; se mantienen sus pruebas consolidadas y los casos de aceptación pendientes de confirmación individual. Sin nueva APK, SQL ni cambios en producción.

- **Prueba física SWL-201244 · 29/12/2026:** primera alta Los Jodones 6–0 Los 300, 5 H, 1 E de Los 300. Tras la revisión de evidencia de la jugada 19 (bateador habría sido retirado, corredor habría quedado en primera), el Box Score mostrado por el arquitecto confirma 6 C, 5 CL, 3 K, 2 HR, ERA 30.00 y WHIP 5.00. Cálculo validado en dispositivo con evidencia manual; el arquitecto exige captura integrada en la anotación, no revisión rutinaria posterior. En `83f384cef1d771417efd27ae19e19cbbeccf04f9` se incorpora la opción de registro directo del error que evitó el out y que conserva los corredores en sus bases en la reconstrucción, sin duplicar pasos ni inventar desenlaces en jugadas ambiguas. Se conserva la alternativa de evidencia configurable y el contrato/RPC existente; regresiones del formulario, clasificación y Box Score con 5 CL/ERA 30.00 añadidas. [CI solo pruebas](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52578800488) pendiente al registrar. No SQL, no modificación de partidos, no APK intermedia, no V6.0.
