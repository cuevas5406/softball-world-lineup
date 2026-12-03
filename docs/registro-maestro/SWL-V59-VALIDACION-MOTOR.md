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
