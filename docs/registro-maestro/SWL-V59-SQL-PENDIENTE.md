# V5.9 · Inventario de transacciones pendientes del piloto

| Orden | Instalación | Requisitos | Estado |
|---|---|---|---|
| 1 | [Consolidada PF-01, PF-02, PF-11 roster y alta, PF-16, PF-21](../../propuestas_lab/66_pf_consolidada/instalacion.sql) | PostgreSQL 17.11, equivalencia del contrato de LAB y ventana de baja actividad. Orden interno fijado en el archivo. | Autorizada en el commit a951c8b1eb7e8260e97c7936ee44f33cfb9ed3ce, SHA-256 6ee363c4fcc0d4354e94f42dbe3c3f8bf5932b08c996e3a756cc440a5c1e973b. Ensayo aprobado. Reintentos suspendidos por el propietario. |
| Independiente | [PF-13 · Crédito automático al receptor](../../propuestas_lab/67_pf_ponche/instalacion.sql) | Motor defensivo V5.9 con tabla privada de créditos, eventos de conteo y alineaciones vigentes. No depende de la consolidada PF. | Ensayo aislado aprobado. Pendiente de cotejar el catálogo de LAB, autorización específica, instalación y prueba física. [SHA-256](../../propuestas_lab/67_pf_ponche/SHA256.txt) · [Reversión](../../propuestas_lab/67_pf_ponche/reversion.sql) |

Las seis propuestas originales se conservan como referencia en el [dossier](SWL-V59-PF-DOSSIER-AUTORIZACION.md). Su modalidad autorizada es el archivo consolidado. El procedimiento para fichas sintéticas de PF-11 depende de la instalación y exige autorización independiente. PF-06, PF-07, PF-08, PF-10, PF-15, PF-18, PF-19 y PF-20 todavía tienen trabajo de diseño e implementación sin una nueva transacción lista para autorizar.

## Gestión deportiva

- [PF-06](../../propuestas_lab/68_pf_documentos/README.md). Instalación y reversión independientes. Requiere Vault, pgcrypto y la identidad deportiva vinculada de V5.8. Verificar clave y política antes de autorizar. [SHA-256](../../propuestas_lab/68_pf_documentos/SHA256.txt)
- [PF-08](../../propuestas_lab/69_pf_estadios/README.md). Instalación y reversión independientes. Requiere el contrato vigente de administración de roster y equipos. No depende de PF-06 ni de la consolidada. [SHA-256](../../propuestas_lab/69_pf_estadios/SHA256.txt)

- [PF-06 y PF-07 · Consentimiento de roster](../../propuestas_lab/70_pf_consentimiento_documentos/README.md). Requiere el contrato de administración del roster y el secreto de Vault compartido con PF-06. El SQL es independiente de la propuesta 68. Pendiente de autorización e instalación. [SHA-256](../../propuestas_lab/70_pf_consentimiento_documentos/SHA256.txt)

- [PF-08 · Estadio vinculado al reto](../../propuestas_lab/71_pf_estadio_partido/README.md). Instalar después del directorio 69. Requiere contrato de retos V5.6. Ensayo PostgreSQL 17.11 aprobado. [SHA-256](../../propuestas_lab/71_pf_estadio_partido/SHA256.txt)

- [PF-08 · Foto y revisión](../../propuestas_lab/72_pf_revision_estadios/README.md). Instalar después de 69 y 71. El operador debe aprovisionar revisores con autorización independiente. [SHA-256](../../propuestas_lab/72_pf_revision_estadios/SHA256.txt)

## Cadena PF-08 para revisión previa a LAB

Orden **69 → 71 → 72**, con autorización específica. Revertir en orden inverso si se autoriza.

- Commit `1ba810c39616bb1649d49fd2c993cd587738dac3`.
  - `propuestas_lab/69_pf_estadios/instalacion.sql` · `409c4affc3577e4bb93b3559ec1fa60cbd67075bbc982e773feb702c97a4d508`
  - `propuestas_lab/69_pf_estadios/reversion.sql` · `91eb5103bd39d5fde71678baf94f94fa75800bccc640097cbf7eb3d7019df102`
- Commit `4603df42f885a33043eefecd14af8e951a34b4e1`.
  - `propuestas_lab/71_pf_estadio_partido/instalacion.sql` · `93f40216c2a568cd5d45dc59601378395f10845598adf7bc8b1d5ade50392eb4`
  - `propuestas_lab/71_pf_estadio_partido/reversion.sql` · `bf109c803dd50cf05fc23a66ca66bfd9e8230a90a753b3404a8315d28ca50079`
- Commit `b9a35ed24e8b0c0061d93fafd130cf3e54c059d9`.
  - `propuestas_lab/72_pf_revision_estadios/instalacion.sql` · `9191949e86636eef93767620ce844dd9a98198dfc301056255e88f96743b7938`
  - `propuestas_lab/72_pf_revision_estadios/reversion.sql` · `ad21b046e831845874f00fc868ca319c6e87b375fe7361dc07c4664ed4637bda`

69 requiere equipos, identidad autenticada y permisos de roster. 71 requiere 69, RPC de retos y aprobación de estadio. 72 requiere 69 y 71, alta autorizada de revisores, control de fotos y auditoría privada. En cada paso verificar RLS, permisos efectivos, funciones existentes y conservación de vínculos.

[PF-18 · Rival externo](../../propuestas_lab/73_pf_rival_externo/README.md) requiere retos V5.6, permisos de roster y la función de plantillas de 58. La propuesta no se ha instalado. [SHA-256](../../propuestas_lab/73_pf_rival_externo/SHA256.txt)

## Cancelación y administración

- **74 · PF-20.** [Candidata y complemento de avisos](../../propuestas_lab/74_pf_cancelacion_confirmada/README.md). Requiere el contrato de retos, sus protecciones de concurrencia y el motor de avisos de 59 para el complemento. Instalar primero el contrato principal y revertir el complemento primero. Pendiente de cotejo y autorización.
- **75 · PF-19.** [Candidata](../../propuestas_lab/75_pf_backoffice/candidata.sql), [reversión](../../propuestas_lab/75_pf_backoffice/reversion.sql) y [SHA-256](../../propuestas_lab/75_pf_backoffice/SHA256.txt). Después de 69 → 71 → 72 y del contrato de campañas V5.9. Requiere Auth con AAL2, sesión vigente y listas de permisos existentes. Revoca las rutas administrativas antiguas para los roles cliente y conserva sus permisos para la reversión. La lectura deportiva solo devuelve fotos aprobadas. El ensayo conjunto PostgreSQL 17.11 validó los contratos archivados y restauró los ACL. Pendientes cotejo de propietarios y permisos efectivos de LAB, MFA real, autorización y transición operativa.

- **76 · PF-13.** [Créditos a SF](../../propuestas_lab/76_pf_defensa_sf/README.md). Requiere el contrato de 54 y es independiente de 67. Instalación, reversión y SHA-256 verificados en PostgreSQL 17.11 aislado.
- **74 · PF-20, transacción conjunta.** [Instalación](../../propuestas_lab/74_pf_cancelacion_confirmada/instalacion-conjunta.sql) y [reversión](../../propuestas_lab/74_pf_cancelacion_confirmada/reversion-conjunta.sql) de cancelación previa al partido y avisos. Depende del emisor de 59. [SHA-256](../../propuestas_lab/74_pf_cancelacion_confirmada/SHA256.txt). Pendiente cotejo y autorización.


## Dependencias funcionales · candidata 82

Candidata en sustitución de la vía suspendida 66. Requiere autorización expresa de instalación y cotejo previo de huellas y permisos. [Archivos, evidencia y reversión](../../propuestas_lab/82_pf_dependencias/README.md).
