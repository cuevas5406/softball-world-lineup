# Inventario y propuestas PF de LAB

Consulta autorizada, 6 de diciembre de 2026, proyecto `wgeziptdoabyicufnrfk`. La transacción devolvió `transaction_read_only=on` y terminó con `ROLLBACK`. Recuentos: 23 partidos, 559 jugadas, 34 peloteros, 2 equipos, 4 usuarios, 4 identidades Auth y 1 vínculo deportivo. Los valores son la línea base de esta lectura. La instalación deberá capturar una nueva línea base para conservar también cualquier registro legítimo añadido después.

## Secuencias y partidos protegidos

| Secuencia | Último valor |
|---|---:|
| `auth.refresh_tokens_id_seq` | 318 |
| `public.swl_player_code_seq` | 39 |
| `public.swl_v57_team_code_seq` | 100001 |
| `public.swl_game_events_id_seq` | 854 |
| `public.team_admin_audit_id_seq` | 2 |
| `public.swl_v56_match_decisions_id_seq` | 58 |

Las huellas MD5 identifican las filas de la línea base. La del partido usa el JSON de la fila; las de eventos y alineaciones concatenan los MD5 de sus filas en orden determinista, por ID de evento o por huella de alineación.

| Partido | Estado | Jugadas | Alineaciones |
|---|---|---|---|
| SWL-044847 | `7392b87ea3e2c51e059ef970417e18f2` | `e2325a5181226b37277f172cc7cc3efb` | `66df567b232dca09ce65ec91b08f155f` |
| SWL-192233 | `8b864458b8201ced29fd4fccd7997b6d` | `008ae3bad8c9274fa1a24f2c370aae2b` | `4f7659432bc4cea2b0e1d985ea2b6310` |
| SWL-723115 | `709691bc6861ff17aaaa412318e3042d` | `6b625311d35b608306c189ac64796361` | `146a9071817ba68d6fe30371bd3d6bae` |

## Dossier de instalación para revisión

PF-01 y PF-16 corresponden al commit `eccb90a946c6d2ba7c0c7d36d01de69aee65ba5c`. PF-21 corresponde a `602414952f5505138977f6408905a10cdf10f2e1`. Las seis huellas coinciden con [el manifiesto](../../propuestas_lab/SHA256-PF-PRIMER-CORTE.txt), comprobado sobre archivos del checkout. Cada propuesta es independiente de las otras dos. Una reversión siempre requiere autorización aparte.

| Propuesta | Archivos | SHA-256 instalación / reversión |
|---|---|---|
| PF-01 | `propuestas_lab/60_pf_registro/instalacion.sql` y `propuestas_lab/60_pf_registro/reversion.sql` | `4eaede01f4d8902515ac8bbd1ec5424f567bc6657a93efd66e8ec50826d10cbf` / `2f0afebed688764af8b9c60a9c6c60b177fd9c8630da4894a4e9c377ba289ff7` |
| PF-16 | `propuestas_lab/61_pf_busqueda/instalacion.sql` y `propuestas_lab/61_pf_busqueda/reversion.sql` | `7881d4731dd7530a2684b54802ab6612ed2a21eeaae4fb9b56ddf23d5ccfdd0b` / `24dad5fd47b541a753626c6bb640c3752a5b441e6c9421dbc47379e8c98098ce` |
| PF-21 | `propuestas_lab/62_pf_inicio/instalacion.sql` y `propuestas_lab/62_pf_inicio/reversion.sql` | `b757b05415895d0307ef2914e47f887edfedf08223046d1804c1ee8481583c9f` / `0df88207ab5cca9ff8579562876e1578ebe5f8c94e9ad800b7b186a0c4d625d0` |

- **PF-01.** Reemplaza `public.swl_v56_set_position_values` y `public.swl_v56_register_player_positions` con sus ACL vigentes. Añade `public.swl_pf_register_and_sign`, ejecutable por `authenticated` con permiso de roster, y una tabla privada de recibos con RLS sin permisos directos de cliente. Depende del generador existente, de `swl_can_manage_roster`, de `swl_sign_player(uuid,uuid,boolean)` y del contrato de posiciones V5.6. En PostgreSQL 17.11 dos conexiones con el mismo recibo devolvieron el mismo código y dejaron un fichaje. Se ensayaron rollback cuando el fichaje falla y rechazo de un payload diferente con el mismo recibo. Restaurar versiones anteriores conserva los recibos y jugadores creados. Verificar antes del cambio que la columna acepte DH.
- **PF-16.** Reemplaza `public.swl_v59_fan_players` y `public.swl_v59_fan_team_search` y conserva sus ACL, con acceso autenticado y denegación a anónimos. Usa la proyección deportiva que ya exige autorización de publicación. Los términos numéricos, abreviados, con acentos y los falsos positivos se verificaron aislados, junto a la privacidad y reversión. Son funciones de lectura. El alcance de estas pruebas no incluyó una carrera de escritura.
- **PF-21.** Reemplaza los cuerpos de `swl_private.v59_notice_start_guard` y `swl_private.v59_notice_game`, que siguen detrás de los mismos triggers privados. Depende del esquema de notificaciones instalado y de las validaciones existentes del encuentro. En PostgreSQL 17.11 se verificaron bloqueo a 31 minutos, inicio a 30 e invalidación de avisos, además de la reversión. Las pruebas concurrentes de avisos validaron registro y reclamación mediante conexiones independientes. La nueva versión también reemplaza el cuerpo de `public.swl_v59_notice_tick()` y conserva su ACL exclusiva de service_role. En PostgreSQL 17.11, dos conexiones comprobaron que el tick difiere el aviso durante el inicio, que un inicio confirmado impide su emisión y que un inicio revertido permite emitirlo al siguiente tick. Un inicio posterior invalida el aviso ya emitido. La reversión no reactiva avisos ya invalidados.

Antes de instalar, comparar las definiciones, propietarios, ACL, dependencias y restricciones contra las esperadas y tomar una nueva línea base. Abortar ante diferencias fuera del alcance aprobado. Después de cada transacción, verificar por separado recuentos, secuencias, huellas de estado, eventos y alineaciones de los tres partidos, y permisos efectivos. Las instalaciones no contienen DML deportivo histórico. La invalidación de PF-21 ocurre en un inicio futuro válido. La comparación posterior en LAB queda pendiente porque no hubo instalación.

## Vinculación y visibilidad deportiva

| Propuesta | Commit de los archivos | Carpeta con `instalacion.sql`, `reversion.sql` y `SHA256.txt` |
|---|---|---|
| PF-02 · Solicitud por código SWL | `f9745a9788bff372bccd5d118ad67cee03b0c880` | `propuestas_lab/64_pf_invitacion/` |
| PF-11 · Autorización desde roster | `87c664d1ba71b7a1efddea9c9957ce24e33bd43e` | `propuestas_lab/63_pf_visibilidad/` |
| PF-11 · Autorización durante el alta | `30e2c6ed01cefbaebdeb56288d4b1726287820c4` | `propuestas_lab/65_pf_visibilidad_alta/` |

- **PF-02** añade `public.swl_pf_link_request` para `authenticated` y un registro privado de solicitudes. Depende de las verificaciones de identidad y emisor de V5.8 y conserva la protección de vinculación de V5.9. El ensayo aislado verificó solicitud, aprobación y conservación de la identidad al revertir. La instalación no crea vínculos. No depende de PF-01, PF-16 ni PF-21.
- **PF-11 desde roster** añade `public.swl_pf_publication` para `authenticated` y auditoría privada con RLS. Depende de la acreditación de adultos y la proyección Fanático de V5.9. El ensayo de Fanático verificó publicación sin cuenta vinculada, rechazo de una cuenta ajena y retiro. La instalación no acredita fichas.
- **PF-11 durante el alta** depende de PF-01 y de PF-11 desde roster. Añade `public.swl_pf_register_public_player` para `authenticated`, que reutiliza las validaciones del equipo y el recibo idempotente. El ensayo comprobó alta desde una cuenta autenticada, rechazo sin mayoría de edad verificada, reintento y respeto al retiro. Revertir esta capa primero. Las reversiones conservan las decisiones y los datos registrados.
- Para el piloto, aplicar el [procedimiento específico de fichas sintéticas](../../propuestas_lab/63_pf_visibilidad/README.md) previa autorización independiente. La comparación contra las huellas y secuencias de LAB se hará antes y después de cualquier instalación autorizada.
