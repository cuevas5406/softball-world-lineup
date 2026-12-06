# SWL V5.9 · Transacción consolidada para autorización LAB

Instalación en orden PF-01, PF-02, PF-11 roster, PF-11 alta, PF-16 y PF-21. Reversión en orden inverso. Cada archivo contiene un solo BEGIN y COMMIT. El generador conserva los cuerpos de las propuestas y añade validaciones comunes. Verificar los bytes de los archivos con SHA256.txt. Las seis propuestas originales permanecen en sus rutas.

## Antes de ejecutar en LAB

Confirmar el proyecto wgeziptdoabyicufnrfk, PostgreSQL 17.11, los cuerpos, propietarios, ACL y contratos instalados contra el dossier. La comprobación exacta del catálogo de LAB y el inventario actualizado de los partidos y secuencias deben hacerse con autorización. El inventario previo es una referencia, no un límite para datos nuevos. Verificar que la restricción instalada admita DH y tomar una línea base en lectura con huellas de SWL-192233, SWL-044847 y SWL-723115. Mantener una ventana con baja actividad. Los archivos bloquean las tablas deportivas y de avisos indicadas con espera limitada. Si una dependencia, permiso, huella o dato difiere, detener y ejecutar ROLLBACK.

## Dentro de la transacción

Las validaciones comprueban versión, firmas, triggers activos, presencia de los tres partidos, seguridad de las RPC, ACL, RLS y acceso directo a las tablas nuevas. Se toma una línea base dinámica de las filas de las tablas protegidas, usuarios, identidades y secuencias deportivas. La comparación final se realiza antes del COMMIT. Se desactiva el filtrado por RLS para la transacción de instalación para que PostgreSQL aborte si la cuenta operadora no puede leer la línea base completa. Una excepción invalida toda la transacción. Usar un cliente que detenga la ejecución ante el primer error. Confirmar COMMIT y cotejar las huellas con una consulta independiente. El proyecto remoto se verifica fuera del SQL.

La reversión preserva fichajes, identidades, fichas, recibos y decisiones de privacidad. Retira la tabla de solicitudes de vínculo PF-02, incluidas las solicitudes pendientes. Antes de autorizar una reversión real, inventariar esas solicitudes y preparar su respaldo. No reactiva avisos ya invalidados. Requiere autorización independiente.

## Evidencia aislada

PostgreSQL 17.11 en loopback pasó el paquete completo, la inyección de pérdida de jugadas con ROLLBACK, el alta desde dos conexiones sin duplicar ni cambiar de identidad, la lectura pública con otra cuenta autenticada, la carrera inicio/tick con rollback y posterior invalidación, y la reversión conjunta. Los partidos con los códigos protegidos dentro del ensayo son sintéticos. La fixture usa dobles para dependencias de fichaje y emisión. La matriz deportiva y de notificaciones existente cubre sus contratos por separado. Quedan pendientes el cotejo del catálogo exacto de LAB, la instalación y las pruebas físicas.

### Equivalencia del contrato PF-02

El ensayo carga `contrato_pf02.sql` solamente en loopback. Comprueba MD5 de cuerpo `3b70bcc9481930facaca7e1740c0db3a` para el emisor y `4285245235f49eeaaeaeac5384eb70d6` para el propietario. Las funciones se copiaron del catálogo de LAB en lectura. El entorno reproduce la ACL del emisor, el esquema privado, las ACL y políticas de las tablas de autorización y el contexto de usuario autenticado. Los datos son sintéticos. El propietario designado es distinto del creador para garantizar cobertura de la diferencia. La aprobación verifica correo confirmado y estable, administración vigente y ausencia de vínculo previo. La comprobación humana de que una cuenta pertenece al pelotero sigue siendo responsabilidad del aprobador. La corrección se limita al ensayo y deja los SHA-256 de instalación y reversión intactos.
