# Solicitudes de autorización SQL para V5.9

Proyecto exclusivo de todas las solicitudes: **LAB `wgeziptdoabyicufnrfk`**. Cada grupo requiere autorización explícita del propietario. La propuesta 66 sigue suspendida y queda excluida, incluidas sus piezas originales.

Las reversiones requieren autorización propia. Antes de ejecutar, cotejar funciones, firmas, propietarios, permisos y RLS y registrar una línea base. Dentro de cada transacción verificar conservación de partidos, estadísticas, equipos, usuarios, identidades, vínculos y secuencias. Confirmar el COMMIT en otra sesión y volver a verificar las huellas de SWL-192233, SWL-044847 y SWL-723115. Ante una discrepancia, hacer ROLLBACK.

## Defensa

Motor 54, ACL y alineaciones vigentes. 67 es independiente. Aplicar 76 antes de 79 y revertirlas en orden inverso. Evidencia aislada: ponche y cambio de mitad en 67, SF y Deshacer en 76, asistencia en error sin out en 79.

| Propuesta | Commit | Operación | Ruta | SHA-256 |
|---|---|---|---|---|
| 67 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Instalación | [`propuestas_lab/67_pf_ponche/instalacion.sql`](../../propuestas_lab/67_pf_ponche/instalacion.sql) | `5420eff4853c285dd352244a909010841808c6c34153744eeb0ec1e91c6f71ec` |
| 67 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Reversión | [`propuestas_lab/67_pf_ponche/reversion.sql`](../../propuestas_lab/67_pf_ponche/reversion.sql) | `2300da73c117aa18b667a70e550fa5ad295abf8671cd1c0b1c3a62a6ce4d438e` |
| 76 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Instalación | [`propuestas_lab/76_pf_defensa_sf/instalacion.sql`](../../propuestas_lab/76_pf_defensa_sf/instalacion.sql) | `812fe7111c5c0e6572a159ea7232da36d29051281bf86fc7fe9d0dd009f34f12` |
| 76 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Reversión | [`propuestas_lab/76_pf_defensa_sf/reversion.sql`](../../propuestas_lab/76_pf_defensa_sf/reversion.sql) | `951486dce2808ebf765a6eef436c4a3e222421abd3ef7996e8f6f3dc05e18783` |
| 79 | `4c912f30b2f537c0f6c1a6fe7874bb507f682956` | Instalación | [`propuestas_lab/79_pf_asistencia_error/instalacion.sql`](../../propuestas_lab/79_pf_asistencia_error/instalacion.sql) | `883251faf52810d86491975f86e0056cbf13213e4a3f8b04bda545ec52cd1d5b` |
| 79 | `4c912f30b2f537c0f6c1a6fe7874bb507f682956` | Reversión | [`propuestas_lab/79_pf_asistencia_error/reversion.sql`](../../propuestas_lab/79_pf_asistencia_error/reversion.sql) | `c51c88f5ab7a2cff8d053a47c6310673df952b39b2112aaaf4a0a243f022d7a4` |


### Defensa · complemento 80

Solicitar autorización expresa en **LAB `wgeziptdoabyicufnrfk`** para aplicar 80 después de 67 → 76 → 79. La reversión de 80 precede a la de sus dependencias. El ensayo PostgreSQL 17.11 confirmó la marca, su proyección y la reversión con créditos conservados. Cotejar las funciones y ACL de LAB y aplicar los controles de preservación descritos arriba.

| Operación | Commit | Ruta | SHA-256 |
|---|---|---|---|
| Instalación | `e8f3148d647d71b425d5f3aa366d9980bf1762b3` | `propuestas_lab/80_pf_cobertura_defensiva/instalacion.sql` | `8376928cbe6f245fe53684437b6cbec3b6cb9e2b910d0aba5efb14f7655b450f` |
| Reversión | `e8f3148d647d71b425d5f3aa366d9980bf1762b3` | `propuestas_lab/80_pf_cobertura_defensiva/reversion.sql` | `f3e243d3b4a47aaa8f19beb0670264139c23ecc9f9a621629e570d1872473013` |

## Documentos

Cotejar pgcrypto, permisos de roster y provisión de Vault autorizada. Evidencia aislada: cifrado, separación de alcances, revocación y reversión.

| Propuesta | Commit | Operación | Ruta | SHA-256 |
|---|---|---|---|---|
| 68 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Instalación | [`propuestas_lab/68_pf_documentos/instalacion.sql`](../../propuestas_lab/68_pf_documentos/instalacion.sql) | `c676c4b481c329aeaa4161bbb2b2f8cc7a0566e073ecde5e50c67b07c6c23492` |
| 68 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Reversión | [`propuestas_lab/68_pf_documentos/reversion.sql`](../../propuestas_lab/68_pf_documentos/reversion.sql) | `918db4de561d8ae1877fca4d51cf2660ad728cd11f251a67661c525a6cfa6732` |
| 70 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Instalación | [`propuestas_lab/70_pf_consentimiento_documentos/instalacion.sql`](../../propuestas_lab/70_pf_consentimiento_documentos/instalacion.sql) | `71ffd5432c0c2b5fb566536bb04f67cc0ccb7a01651d9df0eaf35af5d686c051` |
| 70 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Reversión | [`propuestas_lab/70_pf_consentimiento_documentos/reversion.sql`](../../propuestas_lab/70_pf_consentimiento_documentos/reversion.sql) | `c32331c88b39fda545e67da912186b87501fd3b43dbe224ed1cdc28b6ba4b48a` |

## Estadios y Backoffice

Instalar 69 → 71 → 72 → 75 y revertir en orden inverso. Cotejar roster, retos, campañas y Auth. Evidencia: cadena y ACL ensayadas con PostgreSQL 17.11 y MFA con GoTrue aislado.

| Propuesta | Commit | Operación | Ruta | SHA-256 |
|---|---|---|---|---|
| 69 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Instalación | [`propuestas_lab/69_pf_estadios/instalacion.sql`](../../propuestas_lab/69_pf_estadios/instalacion.sql) | `409c4affc3577e4bb93b3559ec1fa60cbd67075bbc982e773feb702c97a4d508` |
| 69 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Reversión | [`propuestas_lab/69_pf_estadios/reversion.sql`](../../propuestas_lab/69_pf_estadios/reversion.sql) | `91eb5103bd39d5fde71678baf94f94fa75800bccc640097cbf7eb3d7019df102` |
| 71 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Instalación | [`propuestas_lab/71_pf_estadio_partido/instalacion.sql`](../../propuestas_lab/71_pf_estadio_partido/instalacion.sql) | `93f40216c2a568cd5d45dc59601378395f10845598adf7bc8b1d5ade50392eb4` |
| 71 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Reversión | [`propuestas_lab/71_pf_estadio_partido/reversion.sql`](../../propuestas_lab/71_pf_estadio_partido/reversion.sql) | `bf109c803dd50cf05fc23a66ca66bfd9e8230a90a753b3404a8315d28ca50079` |
| 72 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Instalación | [`propuestas_lab/72_pf_revision_estadios/instalacion.sql`](../../propuestas_lab/72_pf_revision_estadios/instalacion.sql) | `9191949e86636eef93767620ce844dd9a98198dfc301056255e88f96743b7938` |
| 72 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Reversión | [`propuestas_lab/72_pf_revision_estadios/reversion.sql`](../../propuestas_lab/72_pf_revision_estadios/reversion.sql) | `ad21b046e831845874f00fc868ca319c6e87b375fe7361dc07c4664ed4637bda` |
| 75 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Instalación | [`propuestas_lab/75_pf_backoffice/candidata.sql`](../../propuestas_lab/75_pf_backoffice/candidata.sql) | `cd92922af62930882e9a5e0f5bd578c4368a12e1a1f2609c881ab850775a225c` |
| 75 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Reversión | [`propuestas_lab/75_pf_backoffice/reversion.sql`](../../propuestas_lab/75_pf_backoffice/reversion.sql) | `9ea61c6846f7bcac5607a63082af24f74db4bc27192fe31773192a1b44c1224f` |

## Rival externo

Cotejar retos y plantillas de 58. Evidencia: dos conexiones, rotación y rechazo de código obsoleto.

| Propuesta | Commit | Operación | Ruta | SHA-256 |
|---|---|---|---|---|
| 73 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Instalación | [`propuestas_lab/73_pf_rival_externo/instalacion-candidata-concurrencia.sql`](../../propuestas_lab/73_pf_rival_externo/instalacion-candidata-concurrencia.sql) | `a74eac9e7a4182d7accb8d170622df91e3a84ca0fef798b1826a59d0eda4e4c2` |
| 73 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Reversión | [`propuestas_lab/73_pf_rival_externo/reversion.sql`](../../propuestas_lab/73_pf_rival_externo/reversion.sql) | `146ae9017e4df7af912c6bef0edf350e947cc31a06213e81eca83c2ac64a9057` |

## Cancelación y retiro

Cotejar emisor 59. 78 solo después de 74 y 75. Revertir 78 primero. Evidencia: concurrencia, doble aprobación, restauración y preservación de un oficial.

| Propuesta | Commit | Operación | Ruta | SHA-256 |
|---|---|---|---|---|
| 74 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Instalación | [`propuestas_lab/74_pf_cancelacion_confirmada/instalacion-conjunta.sql`](../../propuestas_lab/74_pf_cancelacion_confirmada/instalacion-conjunta.sql) | `ee94fbdb68b48ccbe6c5ad969d3cc61e4957923e30621be3d80641c366a740bf` |
| 74 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Reversión | [`propuestas_lab/74_pf_cancelacion_confirmada/reversion-conjunta.sql`](../../propuestas_lab/74_pf_cancelacion_confirmada/reversion-conjunta.sql) | `d3d1346fb8651598a049ad2a04f22ee12d7a9e68b3539b6fb19a5c24a0eb4e68` |
| 78 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Instalación | [`propuestas_lab/78_pf_retiro_administrativo/instalacion.sql`](../../propuestas_lab/78_pf_retiro_administrativo/instalacion.sql) | `2e28a9a5b073f9f4d1b8e471324b09a61aac767761dff80b52146a312c961dc8` |
| 78 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Reversión | [`propuestas_lab/78_pf_retiro_administrativo/reversion.sql`](../../propuestas_lab/78_pf_retiro_administrativo/reversion.sql) | `20a90a9df2d3871af93ebb209304ea0fad1804b4fb756adbca6d81b873462048` |

## Despacho inmediato

Cotejar bandeja y reclamo 59, pg_net y autorizar el despliegue separado del worker único antes de aplicar 77. Evidencia: PostgreSQL aislado con transporte simulado, caducidad, consumo concurrente y reversión.

| Propuesta | Commit | Operación | Ruta | SHA-256 |
|---|---|---|---|---|
| 77 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Instalación | [`propuestas_lab/77_pf_aviso_inmediato/instalacion.sql`](../../propuestas_lab/77_pf_aviso_inmediato/instalacion.sql) | `af6c48ce00a7f09edb75711031ac7cd7633d7140fb7a824483ce0b57c445fbed` |
| 77 | `a6eda0802b7f5a8ffe7ff2ecea9f8773bd1f8384` | Reversión | [`propuestas_lab/77_pf_aviso_inmediato/reversion.sql`](../../propuestas_lab/77_pf_aviso_inmediato/reversion.sql) | `c6008d4329e5d32053305995ea36905d075998872b841a6e04aa0c912fcdf4ad` |

## Decisiones del propietario

- Operadores. Designar al menos dos cuentas distintas con MFA para solicitar y aprobar retiros de Agenda. Precisar quién puede restaurar.
- Revisores. Identificar las cuentas que revisarán estadios y fotos. Confirmar aparte las cuentas de publicidad y de retiro, con sus permisos separados.
- Vault. Autorizar la provisión de la clave de documentos en LAB y designar al custodio y al responsable de recuperación. La clave se entrega únicamente por el mecanismo autorizado.
- Retención. Elegir entre retiro explícito, plazo fijo o vigencia ligada al consentimiento. Indicar plazo, tratamiento de copias y exportaciones, y autoridad de eliminación.

## Puerta de compilación consolidada

El candidato requiere un corte de código fijado, una regresión verde, instalación de las dependencias autorizadas y el cotejo de LAB con el cliente. Deben verificarse los recorridos Backoffice con MFA, el motor defensivo, la sincronización, y los permisos de los tres roles. La compilación se autoriza una vez definidos los pendientes que deban entrar en V5.9. Se usa el workflow de V5.9 y la firma permanente LAB existente, con verificación de huella, recursos, peso y arranque.


## Dossier conjunto · propuestas 86–92

Destino autorizado a solicitar: LAB `wgeziptdoabyicufnrfk`, exclusivamente. Verificar huellas, propietarios, permisos y contratos antes de cada transacción. Confirmar cada COMMIT desde otra sesión y detenerse ante cualquier diferencia. El bloque 89 requiere 88. Los grupos de códigos, estadios y fotos son independientes entre sí. La reversión de un grupo requiere autorización independiente.

| Propuesta | Dependencias | Instalación SHA-256 | Reversión SHA-256 |
| --- | --- | --- | --- |
| 86 | 84 → 85 | [`bdbceb7a6eb52d5da69ce5821a6e3321d18c81f0f320d8eb1ce85844faad4226`](../../propuestas_lab/86_pf11_directorio/instalacion.sql) | [`5e026894728316bb940dc3b3de39f67d6aa02ab73fd0bf719543ba2981f86d10`](../../propuestas_lab/86_pf11_directorio/reversion.sql) |
| 87 | 57, 80 y 84 | [`48180ca19fa1a0efd1e1651d8609c29c888465ef8efd444b3335c6b7fc021682`](../../propuestas_lab/87_pf13_notacion/instalacion.sql) | [`da901e4b44e4c55128a673d3fcb8daf3b5e25d46f3479f00f5a8be3fe58bce08`](../../propuestas_lab/87_pf13_notacion/reversion.sql) |
| 88 | 55 y contrato 83 | [`101e2fb8790089b38c6eba646d22f39b4b26dc6d102befad8f2a288fea7edcef`](../../propuestas_lab/88_pf13_tercer_out/instalacion.sql) | [`48a61d78c3f01a66ff6f393155dad20fd9ba2598b1f1cbba5dafe19565dceca7`](../../propuestas_lab/88_pf13_tercer_out/reversion.sql) |
| 89 | 88 y motor de jugadas vigente; conserva DP de 55 | [`8d76636a6586740522dd90f7b14fde1b87ce5354371f0fc85ad18fc353952fd9`](../../propuestas_lab/89_pf13_tercer_out_variantes/instalacion.sql) | [`6817ec93e49d474516842136201eaca94be2ce12bf694e553874221aeca84952`](../../propuestas_lab/89_pf13_tercer_out_variantes/reversion.sql) |
| 90 | 73 y comprobación de permisos de roster | [`58bdb4491fad0f3e242b66bbf1180e9f5faf623bd8d5e511e8a60995cb41eea9`](../../propuestas_lab/90_pf18_codigos_cortos/instalacion.sql) | [`56d0453d509705bd09c9eb4e477ab44ce75b8e254aef27d240e437b109e3d29d`](../../propuestas_lab/90_pf18_codigos_cortos/reversion.sql) |
| 91 | 69 → 71 → 72 → 75 | [`c5e830bbbb838852d3bdfaca368ddb8d355ea9038bbb3f04f5d85a1a6315b282`](../../propuestas_lab/91_pf08_estadios/instalacion.sql) | [`86af081b4171fc4ef54bba90353018230564b0bfc44e92b11c028b6c52a3ed68`](../../propuestas_lab/91_pf08_estadios/reversion.sql) |
| 92 | 28 y 57; bucket privado existente | [`59ed7dcc1afc8c7655904b41b30c4de2ca17e5cc0e1baf177cadd1ab6fdbf7fa`](../../propuestas_lab/92_pf01_fotografias/instalacion.sql) | [`0ff8114b505d5ba1518e6b96a76a071531a152d9833537492e604d3fb5040be3`](../../propuestas_lab/92_pf01_fotografias/reversion.sql) |

Reversiones con efectos operativos

- **89 → 88**: revertir primero 89. Se conservan instantáneas y eventos registrados. El marcador de reversión de jugadas capturadas exige una versión de cliente compatible con la instalación.
- **90**: rotar códigos cortos emitidos a códigos largos antes de retirar el límite. Se conserva cada solicitud vinculada y habrá que compartir el nuevo código cuando corresponda.
- **91**: retirar el uso de alias y conservar sus filas de auditoría. Las referencias de partidos ya existentes permanecen intactas.
- **92**: retirar la RPC de sustitución. Se conserva el registro de rutas retiradas, el disparador y todos los objetos de Storage. Esta revisión no concede permisos de borrado.

### Habilitación documental separada

La consulta de solo lectura confirmó que las RPC de 81 existen y la tabla privada carece de clave. El guardado debe permanecer bloqueado hasta que el custodio provea su clave respaldada. Instalar el certificado CA en el cliente PostgreSQL de confianza y ejecutar [el asistente de custodia](../../scripts/swl_provision_lab_document_key.py) primero sin `--enable` para consultar presencia y ACL. Después de una autorización específica y de comprobar que el proveedor y el cliente no capturan parámetros en trazas, `--enable` permite vincular el valor ingresado sin eco a una sentencia parametrizada. El asistente exige conexión directa LAB con TLS verificado y no imprime el valor. Validar recuperación y guardado con un documento sintético antes del uso real. La activación de purga de 81 se tramita por separado.

## Propuesta 93 · instalada en LAB

Proyecto exclusivo LAB `wgeziptdoabyicufnrfk`. Requiere la 75, el gestor de campañas vigente y las políticas MFA del bucket `swl-sponsor-banners`. Aplicar el archivo íntegro en una sesión autorizada, con preservación comprobada antes del COMMIT. Confirmar desde otra sesión. La reversión requiere autorización propia y conserva datos.

| Artefacto | SHA-256 |
| --- | --- |
| [Instalación](../../propuestas_lab/93_publicidad_editorial/instalacion.sql) | `b9662de5e9d6f15730080e313380c8d6cba6e061b41947ef514ee0bfc8df1fbe` |
| [Reversión](../../propuestas_lab/93_publicidad_editorial/reversion.sql) | `15012320105c728aab9b745ea23c8e7b231eb66c7cc65e303b94061115c5b17e` |

[Ensayo reproducible](../../propuestas_lab/93_publicidad_editorial/ensayo.py). PostgreSQL 17.11 aislado confirmó que el borrador no aparece en el catálogo público, la edición no reemplaza la campaña vigente antes de publicar, la visibilidad respeta orden y horario, y un escritor concurrente no publica una revisión obsoleta.

## Propuesta 94 · auditoría propia instalada en LAB

[Artefactos y huellas finales](../../propuestas_lab/94_pf19_auditoria/README.md). LAB exclusivamente. Después de 75, 78 y 93. Instalación y preservación confirmadas desde otra sesión. La actualización del portal LAB y su prueba con la cuenta MFA existente siguen pendientes. Continúan separados la designación de dos operadores de retiro, la custodia documental y la autorización de la APK consolidada.

## Propuestas 95 y 96 · estadios y auditoría visible

95 instalada en LAB y confirmada desde una sesión independiente. [96 preparada para autorización posterior](../../propuestas_lab/96_pf19_auditoria_estadios/README.md). Requiere 91, 94 y 95. La reversión requiere autorización independiente.
