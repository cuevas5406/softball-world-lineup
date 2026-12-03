# SWL V5.9 — Validación del motor

Se mantiene el candidato LAB `371fe498b510f127b973b45daac5d8c8658513089e654c33a263638f59811835`. Ensayo ensamblado de este corte `981d52d5d60e160746fd981530919e5181104b906c21217fe11f92b8c461f8f3`. El ensayo es desechable y no utiliza LAB ni Oficial.

## Procedencia y límites

- `swl_v56_lock_batting_turn(uuid,bigint)` y `swl_v57_defensive_error(uuid,bigint,text,uuid,jsonb)` coinciden con los MD5 de catálogo LAB `c6a5b4bb6b71194fe235c479bf274144` y `e8ee368c3b21de14999e13b0168fda26`. El trigger de corredores se extrajo literalmente del respaldo previo a la instalación de cancelación. Falta la huella actual de ese trigger para demostrar paridad de versión.
- Se usa el código versionado del cierre, ocupación de bases, validación de corredores y acumulación de pitcheo. La huella LAB de esas dependencias no se había inventariado. La prueba de error real cubre el tercer out de un corredor sin anotar carrera y valida rollback si se intenta acreditar un out de más. El cierre recibe pares de estados y verifica decisiones, independientemente de la acción que causó la transición.
- Se localizaron cuerpos con las huellas de LAB de `swl_v56_record_plate_action`, `swl_v57_batted_ball`, `swl_v57_cl_box_evidence`, `swl_v57_defensive_error_with_cl`, `swl_v57_double_play`, `swl_v57_double_play_advanced` y `swl_v57_undo_last_out`. Aún no se ejercieron juntos como cadena real en este fixture. Los casos anteriores que usaron dobles conservan la etiqueta de sintéticos.
- Falta la definición exacta de `public.swl_v56_special_play(uuid,bigint,text,uuid,jsonb)` con MD5 `1d6762a6fd9731595ab7f0bdb44c7374`. Tampoco se localizó una definición de `public.swl_v53_inning_delta` y se necesita su firma exacta y cuerpo para los casos que anotan carrera. Se necesita un respaldo de **solo esquema**, con definiciones completas, ACL y triggers de las dependencias de esos flujos, incluidos exclusión/concurrencia de alineaciones, sustitución y cambios de pitcher/posición. Se requiere además el esquema exacto de identidad de corredores, turnos, snapshots de Deshacer y auditorías de cierre. La procedencia necesaria es un respaldo ya disponible o, en otro momento, una autorización independiente para lectura de metadatos. Este trabajo no consulta Supabase.

## Evidencia funcional y criterios de cierre

| Objetivo | Evidencia automatizada existente | Antes de declarar cierre |
| --- | --- | --- |
| Fanático, favoritos y pizarra | `swl_official_scoreboard_test.dart`, pizarra de solo lectura, equipos y jugadas de favoritos | Recorrer el hub en Android y la actualización Realtime |
| Perfiles y buscador | `swl_quick_player_card_test.dart`, ficha, historial y error; ensayo PG17 de publicación y revocación | Búsqueda completa con permisos y datos LAB |
| Desplegables y carga discreta | `swl_collapsible_section_test.dart`, `swl_player_hub_test.dart`, apertura y una sola carga | Recorrido en teléfono y tablet con pérdida de red |
| Posición secundaria y alta | `swl_player_position_dropdown_test.dart`, selección y cambio | Alta, cierre automático, reapertura y persistencia real |
| Colores | `swl_official_scoreboard_test.dart`, selección y guardado de un color | Color, logos y recuperación tras reinstalación |
| Agenda y fechas | `swl_agenda_date_test.dart`, orden absoluto con zonas horarias, desempates, fecha ausente y día en español | Confirmaciones y agenda conjunta en LAB |
| Invitaciones y exportaciones | `swl_player_invitation_test.dart`, opción de compartir, renovación y revocación; `swl_box_score_export_test.dart` | Recibir WhatsApp, imagen y PDF en dispositivos |
| Publicidad y Backoffice | `swl_ad_banner_test.dart`, posición, prioridad y vigencia; ensayo PG17 de permisos y campañas | Consentimiento, visibilidad por rol y arranque en APK firmada |
| Firma y entrega | CI valida huella y copia del logo | Aprovisionamiento LAB y prueba física de la única APK |

Se conserva el [protocolo de piloto y el índice del manual](SWL-V59-PILOTO-EQUIPOS.md). El manual definitivo se completa con capturas reales una vez aprobada la APK. La solicitud única de instalación queda pendiente de completar y pasar la integración que aún falta.

## Resultados publicados

- [PostgreSQL 17.11 y evidencia aislada](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47090211082/job/144196846750). Se verificaron el error defensivo versionado, el cierre versionado, la reversión de créditos privados, el rechazo concurrente de una versión obsoleta y la propagación de errores de PostgreSQL al workflow. [Artefacto](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47090211082/artifacts/15710817276).
- [Flutter y compilación LAB](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47090211060/job/144196847690). Pasaron 278 pruebas Flutter y 88 contratos Python. Analyze reportó 53 hallazgos. Se generó el bundle Flutter interno sin firma y se comprobó que el logotipo empaquetado coincide con el original. También se compararon los iconos de lanzamiento con el ZIP de V5.8. [ZIP de fuentes y evidencias](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47090211060/artifacts/15711355424).
- La etapa de APK se detuvo por falta del almacén persistente LAB. Quedan pendientes el arranque en Android, la actualización y la comparación de tamaño. Una prueba de actualización sobre un APK V5.8 vuelto a firmar comprueba la migración bajo un certificado compatible. La actualización sobre una instalación existente depende del certificado con el que se firmó esa instalación.

Los resultados de esta fase sustituyen las dependencias pendientes descritas arriba.

## Dependencias cerradas con el catálogo LAB

El 3 de diciembre se consultó únicamente el catálogo de LAB `wgeziptdoabyicufnrfk` mediante transacciones `BEGIN READ ONLY` terminadas con `ROLLBACK`. Se confirmó PostgreSQL 17.11 y `transaction_read_only=on`. No se consultaron filas de aplicación ni se llamaron RPC deportivas. Las definiciones recuperadas se incorporaron al ensayo aislado en [motor_lab.sql](../../propuestas_lab/54_v59_privada/motor_lab.sql), con verificación de `md5(prosrc)` al cargarlas.

- `swl_v56_special_play(uuid,bigint,text,uuid,jsonb)` → `1d6762a6fd9731595ab7f0bdb44c7374`.
- `swl_v53_inning_delta(jsonb,jsonb,integer,boolean,integer,integer,integer,integer)` → `2f032cd9736dae4db7fd85f2075d3df5`.
- Se cotejaron las definiciones, restricciones, ACL, RLS y políticas de partidos, eventos, alineaciones, turnos y roster. Las huellas de los triggers de corredores, alineaciones, inicio, knockout y mánager coinciden con las funciones del ensayo. La identidad de corredores y el snapshot de doble play se reproducen con el esquema y restricciones del catálogo.

### Alcance de las comprobaciones

En [PostgreSQL 17.11 aislado](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47094464282) se ejecutaron avances, carrera anotada por error sin hit, out en home con asistencia, doble play y Deshacer, sustitución del corredor, relevo con permuta defensiva, cierre por carrera ganadora, KO, súper KO y llegada a extras con corredor fantasma. También se verificó el Box Score, la fuente oficial de acumulados filtrada por equipo, la ausencia de créditos inventados en un histórico sintético, y la concurrencia de dos transacciones contra la RPC real de out. Se comprobó la invisibilidad de créditos privados para lectores sin acceso, el rollback de instalación y la reversión posterior conservando los créditos privados. Para la prueba de acumulados se preparó un partido con estado `OFFICIAL`. Queda por recorrer físicamente la firma del acta y la sincronización entre dispositivos.

En Flutter, el formulario vuelve a la pantalla anterior después de recuperar un fichaje interrumpido. Si el jugador ya figura en el roster, el reintento informa el resultado sin repetir la escritura. Si falta el fichaje, se completa sin repetir el alta. [CI Flutter](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47094686242) pasó 278 pruebas y 88 contratos, registró 53 hallazgos de Analyze, generó bundle interno y comparó byte por byte el logo empaquetado. La etapa de APK se detuvo en la comprobación del almacén de firma permanente LAB. La suite verifica regresiones generales. El recorrido físico del formulario recuperado queda en el piloto.

La instalación en LAB y la disponibilidad de sus RPC siguen sujetas a autorización. El candidato instala las funciones y tablas nuevas. La entrega APK requiere la firma permanente, y la actualización de una instalación existente requiere que su certificado sea compatible. Arranque, tamaño final, actualización sobre una instalación real y sincronización entre dos dispositivos quedan pendientes. Se mantiene el [plan de piloto](SWL-V59-PILOTO-EQUIPOS.md).

El ensayo final del commit `bfb67e0` añadió el doble play avanzado por tiempo con carrera, la reversión de esa carrera y el hit con out de corredor. GitHub Actions verificó esos casos, el bloqueo concurrente (una versión, una jugada y un crédito) y la reversión posterior con el evento y el crédito privado conservados. [Evidencia final](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47094686060/artifacts/15712786891). El [paquete de instalación](../../propuestas_lab/54_v59_privada/README.md) contiene la solicitud única, el plan de control, la reversión y los riesgos residuales.

[ZIP del corte verificado en Flutter](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47094686242/artifacts/15713305683).

## Instalación controlada en LAB

El 3 de diciembre de 2026 se instaló el candidato autorizado del commit `bfb67e0d68f28d13f4d1f087186b558599c0df74` en `wgeziptdoabyicufnrfk`, PostgreSQL 17.11. SHA-256 comprobado contra el archivo de GitHub: `371fe498b510f127b973b45daac5d8c8658513089e654c33a263638f59811835`.

- Los cuerpos de las 19 funciones contrastadas y de los cuatro guardas adicionales coincidieron con el ensayo. Se registraron la definición, propietario y ACL de 22 funciones existentes y el inventario del esquema, restricciones, triggers, ACL y políticas de las 36 tablas de la línea base. La huella de ese inventario fue `237c0e7059a9c78765dd5d258dbe83eb` antes y después.
- Se ejecutó el cuerpo autorizado dentro de su transacción, con controles automáticos antes de la primera modificación y antes del `COMMIT`. El resultado fue `SWL_V59_CONTROLES_PRE_COMMIT_APROBADOS`. Una transacción de solo lectura posterior confirmó la persistencia de las funciones y tablas nuevas. El instalador de reversión posterior sigue disponible y su ejecución requiere autorización independiente.
- Se verificaron las ocho RPC públicas V5.9 (`swl_v59_event_fielding`, `swl_v59_spectator_box_source`, `swl_v59_record_fielding_play`, `swl_v59_set_public_player`, `swl_v59_public_players`, `swl_v59_public_player_stats_page`, `swl_v59_sponsor_campaigns`, `swl_v59_manage_sponsor`). Tienen EXECUTE para `authenticated`, con los controles de identidad y permisos de cada función. `anon` y `service_role` carecen de EXECUTE. Los dos auxiliares privados carecen de EXECUTE directo para los tres roles.
- Las cuatro tablas V5.9 tienen RLS activo, ninguna política de acceso directo y ACL exclusiva del propietario. Quedaron vacías. Se comprobó adicionalmente con rol `authenticated` sin identidad que las proyecciones devolvieron cero perfiles y campañas, ningún Box Score y ningún crédito. Consentimiento, revocación y campañas con identidad fueron ejercitados en el ensayo aislado. Queda pendiente su verificación funcional con las cuentas del piloto.

### Recuentos agregados de LAB

| Tabla de la línea base | Antes | Después |
| --- | ---: | ---: |
| `auth.identities` | 3 | 3 |
| `auth.sessions` | 103 | 103 |
| `auth.users` | 3 | 3 |
| `public.players` | 33 | 33 |
| `public.profiles` | 3 | 3 |
| `public.rosters` | 35 | 35 |
| `public.swl_game_batting_turns` | 18 | 18 |
| `public.swl_game_events` | 489 | 489 |
| `public.swl_game_lineups` | 20 | 20 |
| `public.swl_live_games` | 18 | 18 |
| `public.swl_player_code_aliases` | 3 | 3 |
| `public.swl_push_devices` | 2 | 2 |
| `public.swl_push_outbox` | 9 | 9 |
| `public.swl_roster_history` | 19 | 19 |
| `public.swl_v56_challenges` | 6 | 6 |
| `public.swl_v56_match_decisions` | 23 | 23 |
| `public.swl_v56_pitcher_changes` | 3 | 3 |
| `public.swl_v56_pitching_events` | 264 | 264 |
| `public.swl_v56_runner_identity` | 0 | 0 |
| `public.swl_v57_cancel_decisions` | 4 | 4 |
| `public.swl_v57_team_settings_data` | 1 | 1 |
| `public.team_admin_audit` | 2 | 2 |
| `public.team_admin_requests` | 0 | 0 |
| `public.team_admins` | 2 | 2 |
| `public.team_managers` | 0 | 0 |
| `public.teams` | 2 | 2 |
| `swl_private.player_identity` | 1 | 1 |
| `swl_private.player_invitation` | 0 | 0 |
| `swl_private.player_link_audit` | 1 | 1 |
| `swl_private.team_owner` | 0 | 0 |
| `swl_private.v57_cl_capture` | 3 | 3 |
| `swl_private.v57_cl_destinations` | 0 | 0 |
| `swl_private.v57_dp_undo_state` | 5 | 5 |
| `swl_private.v57_knockout_audit` | 6 | 6 |
| `swl_private.v57_participation` | 88 | 88 |
| `swl_private.v57_participation_gate` | 1 | 1 |

| Secuencia | Antes | Después |
| --- | ---: | ---: |
| `auth.refresh_tokens_id_seq` | 272 | 272 |
| `public.swl_game_events_id_seq` | 784 | 784 |
| `public.swl_player_code_seq` | 33 | 33 |
| `public.swl_v56_match_decisions_id_seq` | 55 | 55 |
| `public.swl_v57_team_code_seq` | 100001 | 100001 |
| `public.team_admin_audit_id_seq` | 2 | 2 |

Flutter conserva el corte `bfb67e0`: 278 pruebas Flutter y 88 contratos Python aprobados en CI, con 53 hallazgos de Analyze. Se volvieron a ejecutar los 88 contratos y se comparó byte por byte el logo con V5.8. El bundle interno y el ZIP están disponibles. Para la APK consolidada quedan la firma permanente LAB y la comprobación física de arranque, instalación, actualización y tamaño. El piloto cubrirá sincronización entre dispositivos, firma del acta y permisos por rol.

## Preparación de la entrega consolidada

- [Bloque de compilación interna](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47112751192), commit `83a949c`. GitHub Actions compila el bundle sin firma, lo compara con los recursos de la APK LAB V5.8 y verifica la integridad del ZIP. El flujo automático conserva la validación interna cuando falta la firma permanente. La ejecución manual destinada a compilar la APK exige el almacén y conserva el control del certificado.
- [Bloque de actualización](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47112806309), commit `7385907`. El guion Android exige arranque de la versión base, incremento de `versionCode`, conservación de la fecha de instalación y comprobación de la versión efectivamente instalada. Se validó la sintaxis del guion. Las pruebas del emulador requieren la APK firmada.
- [CI consolidada](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47112857079), commit `79d1113`. Pasaron 278 pruebas Flutter y 88 contratos Python. Analyze reportó 53 hallazgos. La comparación del bundle registró cero gráficos faltantes o modificados. Se verificaron también los cinco recursos nativos de Android contra las fuentes V5.8. El logotipo conservó el SHA-256 `5a87193207b459fd005c378347afb8f58a9f31c0b9c54b2a341609f7528aa52a`. [ZIP completo y evidencia](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47112857079/artifacts/15724220459).

La ejecución confirmó que falta configurar `SWL_LAB_SIGNING_KEYSTORE_BASE64`. Quedan pendientes la APK consolidada, su comparación de tamaño con V5.8 y las pruebas de arranque, instalación limpia y actualización en Android. La compatibilidad con instalaciones previas se determinará comparando sus certificados originales. Este bloque no consultó ni ejecutó SQL.

## Firma permanente y auditoría de entrega

- La APK LAB V5.8 del [artefacto oficial de pruebas](https://github.com/cuevas5406/softball-world-lineup/actions/runs/46800153479/artifacts/15567070313) pesa 70 646 445 bytes. Su certificado Android Debug, leído del bloque de firma v2, tiene SHA-256 `05de1a56ee9ab4001b82d9677e2b4240970a665cd809356e47bf9b1610f2e668`. El certificado del ensayo interno V5.9 consultado fue `54a01dbfd42a8a9dede407e61d7bd9c8e7d732ba62c1c01de704d2ca5acbdc44`. Las huellas difieren. El certificado público de la APK no contiene la clave privada.
- La configuración Gradle de `c8d205d` usó `signingConfigs.getByName("debug")`. El workflow de V5.8 compiló en un corredor Linux alojado y publicó la APK. No hubo un almacén privado disponible en el workspace ni en los artefactos de esa ejecución. La recuperación depende de una copia del `debug.keystore` del entorno que generó la APK, con la huella exacta. Si se utilizó una APK compilada desde otra computadora, primero hay que identificar el certificado de esa instalación.
- El commit `c733689` registra la huella y el tamaño de la APK V5.8 en cada validación interna. Cuando la firma configurada coincide, la prueba en Android usa la APK V5.8 original. Cuando difiere, el workflow prepara una copia de ensayo con la misma firma permanente que V5.9. Esa prueba demuestra la actualización entre firmas compatibles. Las instalaciones del certificado anterior requerirán instalación limpia si el almacén original no se recupera. Deben conservarse o exportarse los datos locales antes de desinstalar.
- Los 53 hallazgos del último análisis son informativos y de deprecación. 44 corresponden a importaciones Material, 5 a `DropdownButtonFormField.value`, 3 a `Color.withOpacity` y 1 a `onReorder`. No aparecieron advertencias ni errores críticos. La migración de SDK y widgets queda fuera del corte de firma.
- El propietario debe aprovisionar la clave en una computadora de confianza y guardar la copia cifrada. El procedimiento para cargar los cuatro secretos y la huella pública está en [Firma LAB desde Windows, sin WSL ni GitHub CLI](SWL-V59-AUDITORIA.md#firma-lab-desde-windows-sin-wsl-ni-github-cli). El workflow exige además `SWL_LAB_PUBLISHABLE_KEY`, disponible en los ensayos anteriores. Las claves y contraseñas se cargan directamente en GitHub Actions desde la computadora del propietario.

### Verificación de la firma configurada

[La segunda ejecución del workflow](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47122857892/attempts/2) encontró los cuatro secretos de firma, la clave publicable LAB y la variable SHA-256. El almacén falló al decodificarse en Base64. El commit `1334d8b` permite espacios y saltos de línea sin relajar la validación de la firma. [El nuevo workflow](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47156494598) volvió a rechazar el valor incluso tras quitar espacios. En ese corte pasaron 278 pruebas Flutter, 88 contratos Python y la comparación de recursos del bundle con V5.8 sin faltantes ni cambios. [ZIP verificado](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47156494598/artifacts/15749339881).

Queda reemplazar únicamente el valor de `SWL_LAB_SIGNING_KEYSTORE_BASE64` por la codificación del archivo original que ya está guardado por el propietario. La comprobación de la huella, la APK firmada, las pruebas Android y la comparación de tamaño siguen pendientes.

[Reintento tras la confirmación de configuración](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47156494598/attempts/2). El runner volvió a encontrar los cuatro secretos y la variable de certificado, pero `base64 --decode` rechazó el valor de `SWL_LAB_SIGNING_KEYSTORE_BASE64` después de eliminar espacios. El proceso se detuvo antes de abrir el almacén o comprobar la huella. No se generó una APK. Pasaron 278 pruebas Flutter, 88 contratos Python y la comparación gráfica del bundle con V5.8. [ZIP y evidencia de este intento](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47156494598/artifacts/15752172162).
