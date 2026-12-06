# SWL V5.9 · Dossier único de autorización LAB

Proyecto `wgeziptdoabyicufnrfk`. Propuestas preparadas para revisión. Ninguna se ejecutó en LAB en este corte. Los SHA-256 se calcularon sobre los bytes de cada archivo en el commit publicado.

## PF-01 · Registro y fichaje

Commit completo `eccb90a946c6d2ba7c0c7d36d01de69aee65ba5c`.

- [propuestas_lab/60_pf_registro/instalacion.sql](https://github.com/cuevas5406/softball-world-lineup/blob/eccb90a946c6d2ba7c0c7d36d01de69aee65ba5c/propuestas_lab/60_pf_registro/instalacion.sql) · SHA-256 `4eaede01f4d8902515ac8bbd1ec5424f567bc6657a93efd66e8ec50826d10cbf`
- [propuestas_lab/60_pf_registro/reversion.sql](https://github.com/cuevas5406/softball-world-lineup/blob/eccb90a946c6d2ba7c0c7d36d01de69aee65ba5c/propuestas_lab/60_pf_registro/reversion.sql) · SHA-256 `2f0afebed688764af8b9c60a9c6c60b177fd9c8630da4894a4e9c377ba289ff7`

**Dependencias.** Registro y posiciones V5.6, generador existente, swl_sign_player y swl_can_manage_roster. Verificar que la columna admita DH.

**Permisos.** RPC autenticada con permiso de roster. Conserva ACL de las funciones de posición. Recibos privados con RLS.

**Riesgos y efecto sobre datos.** Acota cambios a funciones y recibos. La reversión conserva los jugadores, pero el contrato anterior vuelve a impedir editar DH.

**Ensayos superados.** DH/1B, reintento concurrente, rechazo de carga distinta, rollback al fallar el fichaje y conservación al revertir.

## PF-02 · Vinculación por código permanente

Commit completo `f9745a9788bff372bccd5d118ad67cee03b0c880`.

- [propuestas_lab/64_pf_invitacion/instalacion.sql](https://github.com/cuevas5406/softball-world-lineup/blob/f9745a9788bff372bccd5d118ad67cee03b0c880/propuestas_lab/64_pf_invitacion/instalacion.sql) · SHA-256 `6b122bed0ef2ca5fe498ac2ca3880728fc8878752c3b410c39f19405c69f3ebf`
- [propuestas_lab/64_pf_invitacion/reversion.sql](https://github.com/cuevas5406/softball-world-lineup/blob/f9745a9788bff372bccd5d118ad67cee03b0c880/propuestas_lab/64_pf_invitacion/reversion.sql) · SHA-256 `20384125cf3571f316bffa004088764220db5774f408fe7712fc711680e1782a`

**Dependencias.** Contratos existentes de cuenta, emisor y roster V5.8; exclusión de invitaciones pendientes.

**Permisos.** swl_pf_link_request para authenticated; aprobación por administrador autorizado. Tabla privada RLS sin acceso directo.

**Riesgos y efecto sobre datos.** El código es público. Una cuenta verificada puede solicitar; quien aprueba debe verificar identidad por un canal independiente. Revertir conserva vínculos y auditoría.

**Ensayos superados.** Solicitud sin tomar posesión, aprobación autorizada y preservación del vínculo al revertir.

## PF-11 · Visibilidad desde roster

Commit completo `87c664d1ba71b7a1efddea9c9957ce24e33bd43e`.

- [propuestas_lab/63_pf_visibilidad/instalacion.sql](https://github.com/cuevas5406/softball-world-lineup/blob/87c664d1ba71b7a1efddea9c9957ce24e33bd43e/propuestas_lab/63_pf_visibilidad/instalacion.sql) · SHA-256 `b05ded8058bc43b78679a2632afdf28c62770d7772dd50d77a3141838310301e`
- [propuestas_lab/63_pf_visibilidad/reversion.sql](https://github.com/cuevas5406/softball-world-lineup/blob/87c664d1ba71b7a1efddea9c9957ce24e33bd43e/propuestas_lab/63_pf_visibilidad/reversion.sql) · SHA-256 `8e5c5b38588af5e8dc0cf17bf09f80527895486a27e2cbe41d5c7303684ba3a7`

**Dependencias.** Proyección Fanático, tabla privada de autorización de adultos y permiso vigente de roster.

**Permisos.** swl_pf_publication para authenticated; solo perfil propio o mánager regular autorizado. Auditoría privada con RLS.

**Riesgos y efecto sobre datos.** La confirmación del mánager exige evidencia de edad y consentimiento. El folio no guarda datos personales. Los retiros y la decisión de ocultar se respetan.

**Ensayos superados.** Ficha sin cuenta, proyección y búsqueda, rechazo de cuenta ajena, retiro y conservación de auditoría.

## PF-11 · Visibilidad durante el alta

Commit completo `30e2c6ed01cefbaebdeb56288d4b1726287820c4`.

- [propuestas_lab/65_pf_visibilidad_alta/instalacion.sql](https://github.com/cuevas5406/softball-world-lineup/blob/30e2c6ed01cefbaebdeb56288d4b1726287820c4/propuestas_lab/65_pf_visibilidad_alta/instalacion.sql) · SHA-256 `407c4a3df3545790f636085973c4749f9de86c22442908c3f9d0cef435a99ee8`
- [propuestas_lab/65_pf_visibilidad_alta/reversion.sql](https://github.com/cuevas5406/softball-world-lineup/blob/30e2c6ed01cefbaebdeb56288d4b1726287820c4/propuestas_lab/65_pf_visibilidad_alta/reversion.sql) · SHA-256 `a2b5553aa6ea8541663ac69f0319c55295b59e599375b007e5530db081deff47`

**Dependencias.** Requiere PF-01 y PF-11 desde roster.

**Permisos.** swl_pf_register_public_player para authenticated. Reutiliza permisos y validaciones de las dos RPC dependientes.

**Riesgos y efecto sobre datos.** El alta escribe cuando el usuario llama la RPC. La instalación no acredita fichas. La reversión quita el punto de entrada y conserva altas y retiros.

**Ensayos superados.** Rechazo sin mayoría de edad, alta y fichaje atómicos, jugador sin cuenta, reintento idempotente y retiro respetado.

## PF-16 · Buscador

Commit completo `eccb90a946c6d2ba7c0c7d36d01de69aee65ba5c`.

- [propuestas_lab/61_pf_busqueda/instalacion.sql](https://github.com/cuevas5406/softball-world-lineup/blob/eccb90a946c6d2ba7c0c7d36d01de69aee65ba5c/propuestas_lab/61_pf_busqueda/instalacion.sql) · SHA-256 `7881d4731dd7530a2684b54802ab6612ed2a21eeaae4fb9b56ddf23d5ccfdd0b`
- [propuestas_lab/61_pf_busqueda/reversion.sql](https://github.com/cuevas5406/softball-world-lineup/blob/eccb90a946c6d2ba7c0c7d36d01de69aee65ba5c/propuestas_lab/61_pf_busqueda/reversion.sql) · SHA-256 `24dad5fd47b541a753626c6bb640c3752a5b441e6c9421dbc47379e8c98098ce`

**Dependencias.** Proyección deportiva Fanático ya instalada. Independiente de las dos propuestas PF-11.

**Permisos.** Reemplaza swl_v59_fan_players y swl_v59_fan_team_search. Conserva ACL verificadas; authenticated permitido y anon denegado.

**Riesgos y efecto sobre datos.** Solo lectura. Aplican restricciones de publicación. Una ficha reservada no aparece por conocer su código.

**Ensayos superados.** Nombres numéricos, abreviaturas, códigos, acentos, falsos positivos, privacidad y reversión.

## PF-21 · Inicio y recordatorios

Commit completo `602414952f5505138977f6408905a10cdf10f2e1`.

- [propuestas_lab/62_pf_inicio/instalacion.sql](https://github.com/cuevas5406/softball-world-lineup/blob/602414952f5505138977f6408905a10cdf10f2e1/propuestas_lab/62_pf_inicio/instalacion.sql) · SHA-256 `b757b05415895d0307ef2914e47f887edfedf08223046d1804c1ee8481583c9f`
- [propuestas_lab/62_pf_inicio/reversion.sql](https://github.com/cuevas5406/softball-world-lineup/blob/602414952f5505138977f6408905a10cdf10f2e1/propuestas_lab/62_pf_inicio/reversion.sql) · SHA-256 `0df88207ab5cca9ff8579562876e1578ebe5f8c94e9ad800b7b186a0c4d625d0`

**Dependencias.** Triggers y funciones de la corrección 07.2. Requiere cotejar cuerpos actuales, incluida la función tick.

**Permisos.** Conserva propietario y ACL de dos funciones privadas de trigger y de swl_v59_notice_tick, exclusiva de service_role.

**Riesgos y efecto sobre datos.** El tick pospone encuentros bloqueados. Un próximo inicio válido invalida avisos vigentes. Revertir no reactiva avisos invalidados.

**Ensayos superados.** Límite 30/31 minutos, inicio y tick en conexiones distintas, COMMIT, ROLLBACK, invalidación posterior y reversión.

## Orden y modalidad de instalación

Orden propuesto **PF-01 → PF-02 → PF-11 roster → PF-11 alta → PF-16 → PF-21**. La dependencia nueva dentro del paquete es PF-11 alta respecto de PF-01 y PF-11 roster. Los demás órdenes son operativos. Para una reversión conjunta usar el orden inverso y una autorización separada.

Cada archivo contiene su propio BEGIN y COMMIT. Concatenar los originales, incluso dentro de otro BEGIN, no proporciona atomicidad total. Sus operaciones son DDL transaccional y comprobaciones compatibles en principio con una sola transacción. La versión conjunta apta para instalación requiere un archivo nuevo con un solo BEGIN y COMMIT, validaciones finales dentro de la transacción, SHA-256 propio, ensayo conjunto y autorización explícita sobre ese archivo. Los ensayos de los seis archivos por separado no prueban ese paquete. Con los archivos aquí identificados la modalidad trazable es aplicar cada transacción en el orden indicado y detenerse ante la primera discrepancia.

Antes de instalar, cotejar esquema, firmas, propietarios, ACL, RLS, triggers y restricciones con las versiones ensayadas. Registrar una nueva línea base de recuentos, secuencias y huellas incluyendo cualquier dato legítimo posterior. Dentro de la transacción, comprobar permisos efectivos y conservación. Hacer ROLLBACK ante cualquier diferencia no prevista. Confirmar después el COMMIT en sesión independiente y repetir recuentos, secuencias y huellas de SWL-192233, SWL-044847 y SWL-723115.

La instalación de estas propuestas no contiene altas deportivas ni acreditación masiva. El procedimiento de fichas sintéticas exige autorización separada y el piloto debe comprobar la proyección integral con una cuenta Fanático independiente.

[Línea base y huellas](SWL-V59-PF-INVENTARIO-LAB.md) · [Auditoría aislada](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47701545608) · [Concurrencia](https://github.com/cuevas5406/softball-world-lineup/actions/runs/47701443654)
