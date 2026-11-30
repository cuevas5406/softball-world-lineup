# Vinculación de peloteros V5.8

El mánager abre la ficha existente en el roster principal, verifica la identidad del pelotero e introduce el correo de una cuenta ya confirmada. La RPC guarda únicamente el hash del token. La app permite compartir el token de 24 horas por WhatsApp, renovar (invalida el anterior) y revocar. El destinatario inicia sesión con su cuenta y canjea el token en Pelotero → Vincular mi ficha. La identidad y el rol existentes se conservan.

Para una cuenta que administra el equipo, la emisión corresponde a otro mánager activo que sea el creador del equipo. Se bloquea la autoemisión. Si el propio creador quiere vincularse, o no hay un verificador independiente elegible, se usa el procedimiento excepcional de verificación. La confirmación del correo acredita control de la cuenta. La revisión de identidad deportiva se delega al mánager autorizado.

La migración amplía la tabla privada de invitaciones, crea una tabla privada de auditoría, instala una RPC de administración y conserva la firma y los permisos de la RPC de canje. Las invitaciones anteriores siguen siendo canjeables y las vinculaciones previas se conservan. El canje vuelve a comprobar el correo, el roster principal y la autorización del emisor. El registro de auditoría conserva identificadores y acciones sin almacenar correos ni tokens. No se modifica ninguna tabla de partidos.
 
El archivo instala y verifica en una sola transacción. Revierte las pruebas con SAVEPOINT, compara huellas y recuentos de 29 tablas y verifica permisos y RLS antes del COMMIT. El archivo de pruebas independiente permite repetir el ejercicio en PostgreSQL aislado. Las vinculaciones permanecen sujetas a las restricciones de unicidad de V5.7.


## Operaciones DELETE

- `DELETE FROM swl_private.player_invitation WHERE player_id=p_player;` revoca la invitación de la ficha o sustituye el token durante la renovación. Exige administración activa del roster principal y pertenencia de la invitación al equipo.
- `DELETE FROM swl_private.player_invitation WHERE account_id=account;` consume la invitación de la cuenta autenticada después de validar y bloquear su fila, e insertar la vinculación. Cualquier error revierte también ese consumo.

## Fundador sin verificador elegible

El operador debe verificar por un canal independiente al titular de la cuenta y su identidad deportiva. Tras autorización separada, emite una invitación excepcional con token generado mediante un CSPRNG, caducidad corta y solo su huella SHA-256; la entrada se asocia al UUID exacto de la cuenta y de la ficha existente. El destinatario canjea el token en la aplicación con su sesión actual. La base conserva la unicidad y registra el canje. La prueba transaccional simula la emisión privilegiada y verifica el canje, la conservación del rol y el consumo. Esta instalación no emite una invitación real.
