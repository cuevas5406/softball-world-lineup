# Vinculación de peloteros V5.8

El mánager abre la ficha existente en el roster principal, verifica la identidad del pelotero e introduce el correo de una cuenta ya confirmada. La RPC guarda únicamente el hash del token. La app permite compartir el token de 24 horas por WhatsApp, renovar (invalida el anterior) y revocar. El destinatario inicia sesión con su cuenta y canjea el token en Pelotero → Vincular mi ficha. La identidad y el rol existentes se conservan.

Para una cuenta que administra el equipo, la emisión corresponde a otro mánager activo que sea el creador del equipo. Se bloquea la autoemisión. Si el propio creador quiere vincularse, o no hay un verificador independiente elegible, se usa el procedimiento excepcional de verificación. La confirmación del correo acredita control de la cuenta. La revisión de identidad deportiva se delega al mánager autorizado.

La migración amplía la tabla privada de invitaciones, crea una tabla privada de auditoría, instala una RPC de administración y conserva la firma y los permisos de la RPC de canje. Las invitaciones anteriores siguen siendo canjeables y las vinculaciones previas se conservan. El canje vuelve a comprobar el correo, el roster principal y la autorización del emisor. El registro de auditoría conserva identificadores y acciones sin almacenar correos ni tokens. No se modifica ninguna tabla de partidos.
 
Ejecutar primero la migración y luego `pruebas_integracion.sql` exclusivamente en PostgreSQL aislado. Las pruebas terminan con ROLLBACK. La instalación usa una sola transacción y una excepción impide su COMMIT. Las vinculaciones permanecen sujetas a las restricciones de unicidad de V5.7.
