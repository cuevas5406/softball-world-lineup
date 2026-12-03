# Auditoría de base V5.9

La punta estable de `pruebas-de-V5.8` es `c8d205d2c6e25524a795de0564a51988c449fdfa`. De ese commit parte `pruebas-de-V5.9`. La referencia de V5.8 supera 269 pruebas Flutter, 85 contratos Python y arranque sin red en Android 15 para LAB y Oficial. El propietario confirmó arranque, inicio de sesión y recepción por WhatsApp de imagen y PDF. La validación V5.9 se contabiliza por separado.

## Cambios de este corte de desarrollo

- Agenda de Mánager y Pelotero con agrupaciones desplegables de acceso directo. Mánager confirma antes de cancelar un encuentro. Próximos confirmados y externos de Mánager se ordenan por hora programada. Las tarjetas de Agenda muestran el día en español y la hora local del dispositivo. Se mantienen las funciones y permisos vigentes de retos y cancelación.
- Fanático conserva el filtro de favoritos y añade búsqueda de equipos y una ficha con datos de equipo, acceso a estadísticas oficiales y opción de compartir el código público por WhatsApp. Los peloteros favoritos abren la ficha deportiva de solo lectura mediante el componente existente.
- Alta y edición de peloteros con selectores de posición, cierre al confirmar el alta y el fichaje, y validación existente. Se conservan las RPC de identidad y la secuencia SWL.
- Colores de equipo con nombres legibles y valores hexadecimales conservados.
- Invitaciones de usuario, invitaciones de pelotero, códigos públicos y encuentros compartibles mediante WhatsApp o correo desde el selector de canal. El envío se confirma en la aplicación elegida.
- El banner acepta contactos por WhatsApp o teléfono sin página web en la configuración existente. Se añadió la pantalla de administración de campañas y lectura de campañas vigentes. Las dos funciones dependen de la autorización del servidor y quedan desactivadas en la compilación LAB actual.
- Las búsquedas de equipo y las pantallas de roster, invitaciones y administración reemplazan las barras repetitivas por estados discretos. El progreso de estadísticas permanece como visualización de datos.
- Workflow LAB específico de V5.9 con Flutter Analyze, pruebas, ZIP, APK y arranque Android. El ensayo de actualización usa una copia de la APK de origen firmada con la clave del emulador.

## Defensa individual en Flutter

El motor de lectura acepta créditos explícitos de PO, A y E por defensor y posición desde un evento oficial, identifica participación en DP y excluye jugadas anuladas. El mismo cálculo abastece acumulados y Box Score. El historial muestra defensor y posición cuando llegan créditos. Los registros históricos mantienen «—» donde falta evidencia y los créditos demostrados se muestran como mínimos. Se mantiene por separado el total de errores colectivos.

La captura Flutter ofrece elegir defensores activos y registrar solo la jugada cuando no se conocen los responsables. Queda desactivada en LAB hasta validar y autorizar la RPC transaccional. LAB aún no publica créditos de V5.9.

## Diseño y dependencias pendientes

La regla 14 de anotación NCAA Softball distingue el out acreditado, la asistencia, el error individual por jugada y la participación en doble play. Cada asistencia se acredita una vez por defensor en la jugada. Una misma acción puede acreditar dos outs distintos y un único DP a cada defensor acreditado en él. Un error puede mover a varios corredores y seguir siendo un único error. Los errores de equipo y los créditos de un defensor requieren evidencia independiente. [Regla 14](https://ncaaorg.s3.amazonaws.com/championships/sports/softball/rules/PRWSB_RulesBook.pdf#page=157)

La incorporación de crédito individual requiere captura opcional rápida, jugador y posición activos en el momento de la jugada, validación de equipo, turno y versión por servidor, y un vínculo transaccional con el evento oficial. El historial y el Box Score deben compartir esos datos con los acumulados. La reversión debe anular el crédito con la misma operación que restaura la jugada. Un partido anterior sin créditos fiables conserva sus valores desconocidos y los errores colectivos registrados. Antes de proponer instalación falta integrar y ensayar el contrato completo en una base aislada.

Flutter consulta una proyección dedicada para el perfil público y el buscador de peloteros. Su disponibilidad depende de autorizar en LAB esa proyección explícita de campos deportivos permitidos, con visibilidad verificable y sin datos de contacto, cuentas ni PIN. La ficha de equipo reutiliza el panel de resultados, historial y acumulados, con el roster administrativo fuera de la vista Fanático. Quedan pendientes la política de carga global, los grupos restantes, la comprobación de persistencia, fichajes y exportaciones en Android, y la administración de campañas desde Backoffice.

Las APK anteriores usan certificados de depuración propios del runner. Las pruebas de reemplazo en el emulador acreditan una actualización con clave compatible. La actualización de instalaciones anteriores sin pérdida de datos necesita su clave original. Falta configurar una clave persistente de LAB y otra de Oficial en canales seguros, probar versión y certificado y acordar la transición para APK antiguas.

El corte permanece en desarrollo. No se ejecutó SQL ni se midieron en V5.9 los flujos físicos de anotación, sincronización, sustituciones, cierre, exportación o tablet.

## Control de binarios

El workflow V5.9 LAB compara los bytes de la candidata con la APK LAB estable de V5.8. Registra el delta en bytes y porcentaje, el SHA-256 del logo usado en Flutter y el inventario gráfico añadido, cambiado o ausente. El workflow conserva la captura de bienvenida y los certificados impresos por Android Build Tools.

El primer flujo interno admitía una firma persistente y recurría a una clave temporal en ausencia del almacén. La sección de firma obligatoria documenta el cambio posterior. La configuración de Oficial queda independiente y las ramas estables conservan sus workflows. La prueba de actualización utiliza una copia compatible de la APK anterior cuando sus certificados difieren. Esta prueba no acredita una actualización directa sobre instalaciones firmadas con claves históricas diferentes.

## Borrador SQL consolidado

[Defensa, visibilidad de fichas y campañas](../../propuestas_lab/53_v59/SWL-V59-borrador-no-ejecutar.sql). Huella SHA-256 `7f0ccd6d26dce765ec791693b4f8885e4568f171da7c7d3dcda542ef808c16ff`. El borrador guarda los créditos junto al evento oficial y amplía únicamente la proyección de Box Score para compartirlos con resultados y acumulados. Una verificación de huella del cuerpo bloquea la sustitución ante una base distinta. El archivo termina en `ROLLBACK` y deja las RPC nuevas sin permisos de acceso externo. No corresponde a un instalador.

Para preparar la instalación: contrastar firmas y permisos efectivos del motor en LAB, ensayar en PostgreSQL aislado errores y DP con sustituciones, créditos ajenos al turno y al equipo, la relación con deshacer y la publicación de fichas solo con consentimiento. El ensayo debe comprobar que fallos de crédito revierten toda la jugada, que no cambia la secuencia SWL y que se conservan partidos, datos de cuenta y eventos de referencia. Flutter prepara captura y buscador. Queda pendiente la validación de captura, buscador, consentimiento y campañas con datos de prueba autorizados.

El ensayo sintético está preparado con base vacía dedicada, roles sin acceso, casos de mánager fuera de turno y rollback de jugada, proyección de DP y reversión, consentimiento de ficha, y campaña de WhatsApp sin web. El script que compone el ensayo solo genera el archivo. Los dobles del motor prueban el contrato de integración y deben complementarse con el motor LAB reproducido antes de instalar.

## Evidencia interna registrada

El corte `340ee22` pasó 275 pruebas Flutter y 85 contratos Python. Flutter Analyze reportó 55 hallazgos. En Android 15, la bienvenida abrió sin conexión en instalación limpia y actualización de prueba con firma compatible. La APK LAB pesó 70.908.649 bytes frente a 70.646.445 de V5.8, un aumento de 0,371 %. El inventario de recursos gráficos Flutter conservó el logo y sus huellas. [Ejecución interna](https://github.com/cuevas5406/softball-world-lineup/actions/runs/46978504641)

Esta evidencia corresponde a una compilación interna. La entrega consolidada requiere confirmar el último corte, cerrar la validación SQL autorizada y comprobar los flujos deportivos en los dos dispositivos.

El corte de código `9222f33` pasó 276 pruebas Flutter y 85 contratos Python. Flutter Analyze registró 58 hallazgos sin errores bloqueantes. Android 15 abrió la bienvenida con el logo en una instalación nueva y en una actualización de ensayo, ambas sin conexión. El reemplazo conservó `firstInstallTime` con una copia de V5.8 firmada para el emulador. Los certificados de las APK originales son distintos. La clave persistente de LAB permanece sin configurar.

La APK LAB de ese corte pesó 71.023.497 bytes, 377.052 más que la APK LAB de V5.8, un aumento de 0,534 %. El inventario de recursos gráficos de Flutter coincide. El ZIP de fuentes superó la verificación de integridad. [Pruebas y compilación](https://github.com/cuevas5406/softball-world-lineup/actions/runs/46979900455) · [Capturas, Logcat y comparación de binarios](https://github.com/cuevas5406/softball-world-lineup/actions/runs/46979900455/artifacts/15660244122)

La captura defensiva, la publicación de fichas y el Backoffice permanecen desactivados hasta la validación y autorización SQL. Queda pendiente la prueba con cuenta y equipos de ensayo en el teléfono y la tablet. La compilación interna no es la entrega consolidada.

## Firma persistente obligatoria de LAB

El workflow de V5.9 LAB exige la misma clave privada para todas sus APK y comprueba la huella pública del certificado antes de publicar el instalador. Si faltan credenciales o la huella no coincide, falla. Se conserva la firma local de desarrollo fuera de ese workflow y no se modifica la firma de Oficial.

Configurar una sola vez en GitHub Actions los secretos `SWL_LAB_SIGNING_KEYSTORE_BASE64`, `SWL_LAB_SIGNING_STORE_PASSWORD`, `SWL_LAB_SIGNING_KEY_ALIAS` y `SWL_LAB_SIGNING_KEY_PASSWORD`, y la variable `SWL_LAB_SIGNING_CERT_SHA256` con la huella pública del certificado. Guardar una copia segura del almacén y las contraseñas. Si se dispone de la clave privada que firmó V5.8 LAB, reutilizarla permite comprobar la actualización directa desde esa APK. Con una clave nueva, el ensayo refirma únicamente una copia de V5.8 para el emulador. Las instalaciones antiguas conservan su requisito de firma original.

## Continuación desde 746e3e0

### Recuperación y custodia de firma

V5.8 LAB en `c8d205d` usó la configuración Gradle de depuración del runner. La ejecución 46800153479 conserva la APK, los registros de Android y el ZIP de fuentes. Ninguno contiene el almacén de firma. La huella pública disponible es `05de1a56ee9ab4001b82d9677e2b4240970a665cd809356e47bf9b1610f2e668`. Solo una copia privada de ese almacén permitiría recuperar su firma.

Si no existe esa copia, ejecutar [el asistente de aprovisionamiento LAB](../../scripts/swl_provision_lab_signing.sh) en un equipo de confianza con GitHub CLI autenticado. Usar dos directorios privados fuera de Git, con el segundo en un medio protegido independiente. El asistente genera una identidad LAB una sola vez, pide la contraseña de forma oculta, comprueba el respaldo byte a byte y provisiona los cuatro secretos y la huella pública. En un reintento reutiliza el almacén. Guardar la contraseña en un gestor seguro. La firma Oficial se administra de forma independiente.

### Estado por objetivo

| Objetivo | Implementación y verificación | Dependencia o pendiente |
| --- | --- | --- |
| Defensa individual | Captura opcional, cálculo en historial, Box Score y acumulados | Ensayar RPC transaccional, permisos, sustituciones y deshacer. Activación LAB requiere autorización |
| Fanático | Navegación, favoritos, buscador de equipos, resultados y fichas de solo lectura | Directorio de peloteros depende de la proyección pública. Recorrido físico |
| Perfiles públicos | Visibilidad deportiva y lectura de datos acotados en Flutter | RPC de consentimiento, búsqueda y estadísticas en LAB. Verificar privacidad y revocación |
| Secciones desplegables | Agenda y grupos de equipos y estadísticas en Flutter | Auditar cobertura de todos los bloques y persistencia de expansión en teléfono y tablet |
| Carga silenciosa | Estados discretos en las pantallas intervenidas y corrección del arranque | Verificar el resto de consultas y la recuperación con conectividad intermitente |
| Agenda | Orden cronológico, día en español, confirmación y filtros por estado | Flujos físicos con retrasos, fechas locales y cancelación |
| Registro y posiciones | Alta, edición, selectores y validaciones Flutter | Verificar persistencia, fichajes y secuencia con la cuenta de ensayo |
| Invitaciones | Selector WhatsApp y correo, con confirmación del envío en la app externa | Prueba física de ambos canales |
| Publicidad y Backoffice | Banner de prueba y UI de campañas, incluida opción solo WhatsApp | RPC y permisos Backoffice en LAB, control de vigencia, lectura y activación |

### Ensayo SQL y rollback

El borrador base conserva SHA-256 `7f0ccd6d26dce765ec791693b4f8885e4568f171da7c7d3dcda542ef808c16ff`. La composición sintética con las nuevas comprobaciones de integridad tiene SHA-256 `cc92fa918da2147ce3dd12186a2906b1238fff4eae6f75f6edfd53a8806870d8`. El ensayo usa una base vacía, ejecuta pruebas dentro de un punto de retorno y termina la transacción en `ROLLBACK`. Después compara datos deportivos y de identidad, definición, propietario y permisos de la función previa de Box Score, y ausencia de objetos nuevos. Los dobles del motor comprueban el contrato y deben complementarse con las RPC reales antes de preparar un instalador LAB. No se ejecutó SQL.

### Flutter Analyze

El resultado de 746e3e0 contenía 53 avisos de deprecación y 5 advertencias. Se corrigió el manejo de suscripciones FCM ante una inicialización parcial, evitando listeners duplicados al reintentar y evitando emitir errores de backend de registro en logs. La prueba de alineación ahora comprueba que una defensa incompleta no se confirma. Las deprecaciones informativas se conservan para una migración de SDK separada.

Se extendieron los estados discretos de carga al perfil vinculado, marcador de Fanático, roster activo y filtros de estadísticas. Se mantienen los controles de reintento y se evita presentar resultados parciales bajo un filtro nuevo.

La ejecución [47006819035](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47006819035) de `c641950` aprobó 276 pruebas Flutter y 88 contratos Python. Analyze bajó de 58 a 53 avisos, todos de deprecación. El ZIP interno pasó la verificación de integridad. La compilación APK se detuvo por ausencia de `SWL_LAB_SIGNING_KEYSTORE_BASE64`. El asistente se probó con una clave desechable, GitHub simulado y dos invocaciones. Confirmó huella idéntica y respaldo byte a byte. La provisión real y el ensayo SQL siguen pendientes.

## Ejecución del ensayo aislado y autorización LAB

La ejecución [47011284997](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47011284997) verificó la huella autorizada y llegó al punto de retorno. PostgreSQL 16 rechazó la referencia ambigua a `event_type` en la RPC defensiva. `ON_ERROR_STOP` detuvo el ensayo y el cierre de conexión revirtió la transacción. No se ejecutaron los controles explícitos posteriores al rollback. La interfaz de Actions mostró éxito porque `tee` ocultó el código de PostgreSQL. La corrección usa Bash con `pipefail`, captura stderr y exige el marcador de integridad al final. El borrador corregido y el nuevo ensamblado deben volver a autorizarse antes de ejecutarlos.

Se preparó una [consulta LAB de solo lectura](../../propuestas_lab/53_v59/SWL-V59-preflight-LAB-solo-lectura.sql) para contrastar firmas, tipos, ACL, ausencia de objetos nuevos y la huella de Box Score. Su ejecución queda pendiente del ensayo corregido y de autorización separada. Cualquier instalación se presentará en un archivo nuevo con SHA-256 y reversión. Ninguna consulta fue ejecutada contra Supabase.

### Aprovisionamiento LAB desde Windows

1. Abrir Ubuntu en WSL con Java (keytool), Git, GitHub CLI y las utilidades GNU. Autenticarse con `gh auth login` con la cuenta que administra el repositorio.
2. Crear un directorio privado fuera del repositorio y otro en una unidad cifrada de respaldo. Usar la ruta real montada en WSL para el segundo.
3. Desde esos archivos de trabajo o una copia del repositorio, ejecutar `bash scripts/swl_provision_lab_signing.sh "$HOME/.swl-lab" "/mnt/e/SWL-LAB-respaldo"`, ajustando el segundo argumento. Introducir la contraseña solo en la consola cuando el asistente la solicite. Conservarla en el gestor de contraseñas.
4. El asistente comprueba la copia, carga cuatro secretos LAB y fija la huella pública. En GitHub Actions, volver a ejecutar el último workflow de la rama `pruebas-de-V5.9`. No cambiar la firma Oficial.

Huellas del corte corregido pendiente de autorización. Borrador `68c62ee5a6e779568d70dda567227b1754ebd6046b63c7baa3436f11c830dbed`. Ensayo sintético completo `7ddcbfc920376fddb45ebf4e1b6544c7c1b886e180be92b32f65dba6cd75c0f9`. Consulta LAB de solo lectura `8ed165621623e5702a0b2417632b20ca247dcdb57dea1acb9b786bb920f5325d`.

### Firma LAB desde Windows, sin WSL ni GitHub CLI

1. Abre **PowerShell** desde Inicio en una computadora de confianza. Ejecuta `winget install --id Microsoft.OpenJDK.21 --exact`. Cuando termine, cierra PowerShell y vuelve a abrirlo. Comprueba que `keytool -help` muestra la ayuda. Si Windows no reconoce `winget`, instala el JDK 21 desde [Microsoft Build of OpenJDK](https://learn.microsoft.com/java/openjdk/download).
2. Abre [Settings → Secrets and variables → Actions](https://github.com/cuevas5406/softball-world-lineup/settings/secrets/actions). Si ya aparecen la variable `SWL_LAB_SIGNING_CERT_SHA256` o un secreto de firma LAB, detente y recupera el archivo existente antes de crear una clave. Si están vacíos y todavía no tienes `swl-lab.p12`, crea un almacén exclusivo para LAB:

   ```powershell
   $lab = Join-Path $env:LOCALAPPDATA 'SWL-LAB'
   $key = Join-Path $lab 'swl-lab.p12'
   New-Item -ItemType Directory -Force $lab | Out-Null
   if (Test-Path $key) { throw 'El almacén LAB ya existe. No lo reemplaces.' }
   keytool -genkeypair -storetype PKCS12 -keystore $key -alias swl-lab -keyalg RSA -keysize 3072 -validity 10950 -dname "CN=Softball World Lineup LAB"
   ```

   Usa una contraseña larga del gestor de contraseñas. Escríbela cuando Java la solicite. Copia `swl-lab.p12` desde la carpeta `%LOCALAPPDATA%\SWL-LAB` a un medio cifrado independiente. Abre ese medio en el Explorador y comprueba que la copia está allí antes de configurar GitHub.
3. En la pestaña **Secrets**, usa **New repository secret** para registrar estos cuatro valores. Pega cada uno directamente en GitHub.

   | Nombre | Valor |
   | --- | --- |
   | `SWL_LAB_SIGNING_KEYSTORE_BASE64` | Resultado que este comando pone en el portapapeles: `Set-Clipboard -Value ([Convert]::ToBase64String([IO.File]::ReadAllBytes($key)))` |
   | `SWL_LAB_SIGNING_STORE_PASSWORD` | Contraseña que creaste |
   | `SWL_LAB_SIGNING_KEY_PASSWORD` | La misma contraseña del PKCS12 |
   | `SWL_LAB_SIGNING_KEY_ALIAS` | `swl-lab` |

   Tras pegar el primer valor, vacía el portapapeles con `Set-Clipboard -Value ''`. Evita usar el historial sincronizado del portapapeles al copiar secretos.
4. En PowerShell ejecuta `keytool -list -v -keystore $key -alias swl-lab`. En la pestaña **Variables**, usa **New repository variable**, escribe `SWL_LAB_SIGNING_CERT_SHA256` y pega el valor público de la línea **SHA256**. Los dos puntos están permitidos.
5. Confirma que el respaldo, los cuatro nombres y la variable existen. Comunica solo que terminaste. La compilación verificará la huella antes de generar la entrega.

### Resultado real del ensayo corregido

[GitHub Actions 47022498391](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47022498391) aprobó en PostgreSQL 16 desechable. Se comprobó la huella autorizada y se superaron los controles de ACL, turno, créditos defensivos, rechazo y reversión atómica, doble play y revocación en la proyección, consentimiento de perfiles, acceso al Backoffice y vigencia de campañas. La salida contiene dos `ROLLBACK` y el marcador `SWL_V59_ROLLBACK_VERIFIED` después de comprobar los datos, los objetos y los permisos. El control de fallo de proceso a través de `tee` se comprobó por separado con un comando que devuelve error. [Archivo SQL y resultado](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47022498391/artifacts/15680210899).

El ensayo utiliza dobles sintéticos para el motor de partidos. LAB sigue pendiente de la autorización de lectura `8ed165621623e5702a0b2417632b20ca247dcdb57dea1acb9b786bb920f5325d` antes de preparar una instalación.

## Contraste real con LAB

Proyecto `wgeziptdoabyicufnrfk`. Se consultó exclusivamente el catálogo en transacciones `READ ONLY` cerradas con `ROLLBACK`. PostgreSQL devolvió `transaction_read_only=on` y versión 17.11. No se consultaron filas de aplicación.

- Se verificaron las diez firmas RPC de la propuesta y la firma de Deshacer. Todas existen. Las once deniegan ejecución a `anon`. El bloqueo interno de turno también la deniega a `authenticated`. El cuerpo de Box Score coincide con el MD5 previsto `81484859fb10061c773f1e690e3a2f9b`. Las tres tablas nuevas y la RPC de captura verificadas no existen.
- Las ocho tablas inspeccionadas tienen RLS. En LAB el identificador de eventos es bigint y usa `swl_game_events_id_seq`; en el fixture era UUID. LAB impone unicidad por partido y versión, relaciones a usuarios y equipos y restricciones de estado y conteo. También hay triggers de participación, sustituciones, sincronización de corredores, knockout y validación de mánagers. El ensayo sintético no reproduce esas interacciones.
- El borrador almacena créditos en `swl_game_events.event_data`. En LAB esa tabla concede SELECT a `anon` y `authenticated`, con política de lectura `USING (true)`. La proyección filtrada de Box Score no controla ese acceso directo. El candidato de instalación debe guardar los créditos en una tabla privada ligada al evento y exponer una proyección autorizada. Tampoco debe publicar teléfono, identidad de cuenta ni datos de administración.
- El siguiente ensayo debe reproducir PostgreSQL 17, el tipo bigint y la unicidad de eventos. Debe verificar anotación, sustitución, cambios de entrada, doble play y Deshacer mediante la misma versión del motor. Debe comprobar aislamiento de ACL, impedir que un lector anónimo reciba créditos nuevos y verificar revocación de perfiles y caducidad de campañas.
- Diseño de instalación pendiente de validar. La transacción deberá comprobar huellas y ACL antes de la primera modificación, crear solo objetos V5.9, preservar la firma y permisos existentes del Box Score y dejar preservados partidos, equipos, peloteros, estadísticas y secuencias. Ante un fallo antes de confirmar se hará `ROLLBACK`. Para una reversión posterior se deberá restaurar la definición y ACL previas de Box Score, retirar entradas RPC V5.9 y conservar los créditos ya registrados en almacenamiento privado hasta resolver su retención. No se solicita todavía autorización de instalación.

### Matriz de cierre

| Objetivo | Implementado | Probado | Pendiente |
| --- | --- | --- | --- |
| Defensa individual, posiciones y Deshacer | Captura y estadísticas Flutter | Ensayo sintético y firmas reales | Proyección privada, ensayo con motor real, validación física |
| Fanático | Agenda, favoritos desplegables, búsqueda y rutas de solo lectura | Pruebas de navegación del corte previo | Directorio de peloteros en LAB y recorrido físico |
| Perfiles públicos | Flutter, consentimiento y RPC en borrador | Ensayo sintético de publicación y revocación | Activación, ACL efectiva y comprobación en LAB |
| Desplegables | Agenda, favoritos, equipos, resultados, bateo, pitcheo, defensa e historial | Suite Flutter y regresión del componente | Recorrido completo en móvil y tablet |
| Carga silenciosa | Perfil, roster, marcador, Box Score, filtros y roles intervenidos | Suite Flutter del corte previo | Conectividad intermitente y revisión de flujos restantes |
| Agenda | Estados, orden, fecha local y confirmación | Pruebas Flutter | Validación física de retos y cancelación |
| Peloteros y posiciones secundarias | Alta y edición en Flutter | Suite Flutter | Persistencia, fichajes y secuencia en LAB |
| Administración de equipo | Colores por nombre y distinción titular/refuerzo | Suite Flutter | Recorrido físico |
| WhatsApp y correo | Invitación, ficha, código y encuentro, más exportación existente | Suite Flutter | Confirmar en teléfono y tablet |
| Publicidad y Backoffice | Banner y pantalla de campañas | Pruebas Flutter y ensayo sintético | Permisos, activación y vigencia real |
| Firma y APK | Check de huella, firma LAB separada de Oficial | Arranque de una compilación interna anterior con firma compatible de ensayo | Provisión de firma LAB y compilación consolidada |
| Regresión deportiva | Flujos existentes conservados | Suite Flutter y ensayos sintéticos | Dos dispositivos, sincronización, juego completo y exportaciones |
| Entrega | Registro Maestro, workflow y fuente versionada | Bundle previo y logo oficial verificados | APK LAB consolidada, ZIP final y balance de cierre |

## Créditos privados y preparación del piloto

El corte `a7f5c2e` mueve los créditos a una tabla privada de eventos bigint. Flutter conserva la lectura pública existente y mezcla créditos por versión desde la proyección autenticada. Se conserva la RPC V5.7 de Box Score. La proyección V5.9 aplica consentimiento, identidad o mánager del encuentro y excluye créditos revertidos. Los históricos siguen sin datos individuales donde no se registraron.

El ensayo desechable [47025551722](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47025551722) aprobó en PostgreSQL 17.11. Verificó permisos de tabla y RPC, lectura de mánager y pelotero, consentimiento y revocación ante Fanático, ausencia de créditos en el JSON público, DP y Deshacer, campañas y rollback. También verificó por separado la propagación de un error real de PostgreSQL a través de `tee`.

El motor de juegos del fixture sigue siendo sintético. La equivalencia con los triggers completos de LAB, el piloto físico y la validación de la APK firmada siguen pendientes. El candidato y la reversión están en [paquete SQL](../../propuestas_lab/54_v59_privada/README.md). El [protocolo de equipos reales](SWL-V59-PILOTO-EQUIPOS.md) incluye la estructura del manual que llevará capturas de la APK aprobada.

### Validación del candidato privado

La ejecución [47026321207](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47026321207) completó el ensayo con PostgreSQL `17.11 (Debian 17.11-1.pgdg13+2)`. Reutilizó los triggers versionados de inicio, participación, knockout y mánager. La simulación verificó defensor sustituido, posición y media entrada, y conservó la jugada pública sin créditos privados. Las lecturas directas con roles `anon` y `authenticated` fueron rechazadas. El ensayo con dos conexiones verificó una espera por bloqueo y produjo `1:1:1` para versión, jugadas y créditos. La reversión posterior produjo `t:t:1:1:f`: RPC V5.9 retirada, Box Score V5.7 conservado, evento y crédito conservados y acceso directo denegado. [Huellas y salidas originales](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47026321207/artifacts/15680124690).

Quedan pendientes una réplica fiel de las dependencias y RPC deportivas reales, incluido el trigger de corredores, y las comprobaciones de Realtime entre dispositivos. El ensayo no usó datos, conexiones ni credenciales de LAB u Oficial. El candidato todavía no se presenta como instalador aprobado. La firma LAB y el piloto requieren intervención posterior del propietario.

El corte Flutter evita cachear créditos autorizados con las jugadas públicas, vuelve a consultar la proyección en la recarga y conserva el historial público cuando la proyección no responde. También reemplaza indicadores invasivos en partidos y equipos administrados por estados discretos. La compilación conserva el control de huella de firma y la comparación byte por byte del logo oficial.

[CI Flutter del corte 683aeb5](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47026321182): 277 pruebas Flutter, 88 contratos Python y 53 avisos de deprecación. Compilación del bundle interno verificada. El ZIP interno superó la comprobación de integridad y su logotipo coincide con V5.8. La etapa APK falló en la validación obligatoria del almacén persistente LAB, todavía sin configurar. [Fuentes y evidencia](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47026321182/artifacts/15680039831).

## Validación del motor con funciones versionadas

Ver [contraste de huellas, dependencias faltantes y matriz funcional](SWL-V59-VALIDACION-MOTOR.md). El candidato LAB conserva su huella. El ensayo incorpora el trigger de corredores y casos de error defensivo y cierre con las funciones recuperadas del repositorio.

### Estado de preparación de entrega

La instalación LAB queda pendiente de autorización expresa. El ensayo final cubre las rutas desplegadas indicadas en [Validación del motor](SWL-V59-VALIDACION-MOTOR.md). La APK consolidada queda pendiente de aprovisionar firma LAB y verificar arranque, actualización y tamaño. El [piloto con equipos](SWL-V59-PILOTO-EQUIPOS.md) conserva las pruebas físicas de roles, permisos, Realtime y cierre oficial.
