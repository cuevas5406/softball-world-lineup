# PF-06 y PF-07 · Documentos de roster con consentimiento

Propuesta adicional a PF-06. Requiere equipos, roster, auth.uid, swl_can_manage_roster, pgcrypto en extensions y el secreto swl_pf_document_key en Vault. Puede ensayarse sin instalar PF-68. La instalación no crea ni cambia secretos.

Un operador de confianza verifica identidad, consentimiento y propósito, y registra por separado la captura y exportación para un mánager, equipo y pelotero concretos. Usar service_role exclusivamente del lado servidor. El folio referencia un expediente protegido y no debe contener datos personales. El cliente del mánager no tiene permiso para emitir o revocar sus propios consentimientos. En el momento de cada lectura ambas autorizaciones deben estar vigentes y el pelotero debe seguir en el roster. No se depende de una cuenta vinculada para el pelotero. El número se cifra y queda fuera de las proyecciones públicas. La auditoría registra el permiso y la operación sin copiar el número. La reversión conserva esos registros.

Antes de autorizar la instalación, verificar Vault y documentar el responsable del consentimiento, acceso a los expedientes, renovación, rotación y custodia de clave, limitación de logs y tratamiento de copias exportadas. Los permisos caducan como máximo a los 90 días. La purga o conservación de los cifrados después de la caducidad requiere una política y una operación autorizada aparte. El receptor puede conservar copias fuera de SWL. La interfaz de Backoffice para verificar consentimientos queda pendiente.

El ensayo aislado de PostgreSQL 17.11 usa un secreto sintético, demuestra captura sin identidad vinculada, rechazo sin permiso, separación de alcances, revocación de ambos permisos, auditoría y conservación al revertir.
