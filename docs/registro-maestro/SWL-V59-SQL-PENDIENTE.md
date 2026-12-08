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
