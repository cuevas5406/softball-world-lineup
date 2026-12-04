# Corrección 02 · Gestión de peloteros

Candidato para LAB `wgeziptdoabyicufnrfk`. Parte de Flutter `975e075`. Requiere aprobación independiente.

## Posiciones

Flutter ya escribía mediante `swl_v56_register_player_positions` y `swl_v56_edit_player_positions`. En el roster y las alineaciones, una denegación de lectura de `players.secondary_position` activa la ruta de compatibilidad sin ese campo. La propuesta consulta ambas posiciones desde `players` mediante una RPC limitada al roster bajo administración vigente o a la propia ficha vinculada. Conserva la ruta anterior mientras LAB no exponga la RPC. Al registrar o editar, una principal en blanco se guarda con el valor histórico `EP` y la secundaria vacía se conserva como opcional. El servidor sigue aplicando los permisos existentes de escritura.

El diagnóstico de lectura se reprodujo con PostgREST simulado. Falta comprobar las columnas y los valores efectivos de SWL-0033 y SWL-0034 en LAB tras autorización y reabrir la app en Android. La instalación no rellena posiciones históricas.

## Invitación por WhatsApp

El administrador del roster principal emite un secreto de un solo uso, con vigencia de 24 horas. El destinatario puede crear su cuenta usando el registro existente y usa el secreto después de verificar el correo de su propia cuenta. El mánager no debe conocer ese correo. La solicitud consume el secreto de invitación y devuelve un segundo secreto a esa cuenta. Para confirmar, el mánager verifica la identidad en la conversación conocida del pelotero y pega el secreto que recibió allí. No debe aprobar un código de un contacto desconocido. La confirmación es explícita y conserva el código deportivo original.

Las credenciales de cada etapa se guardan como huellas en una tabla privada. Los clientes carecen de acceso directo. El canje comparte el cerrojo transaccional del flujo por correo y utiliza sus verificaciones de emisor y sus restricciones de identidad. La aprobación exige que la cuenta y la ficha estén libres, y que no exista una autorización por correo vigente que compita. Una ficha vinculada conserva su identidad y su auditoría. El flujo de correo sigue disponible en su diálogo actual.

## Ensayo y reversión

En PostgreSQL 17.11 desechable, preparar una base UTF-8 vacía llamada `swl_players_isolated` en loopback, con rol local `postgres` y Psycopg 3. Ejecutar `python3 propuestas_lab/56_v59_peloteros/ensayo.py PUERTO`. El ensayo usa el contrato versionado de registro y edición, un generador SWL sintético y el control de emisor V5.8. Confirmó alta SS/2B y P/1B, edición y borrado opcional, lectura desde otra conexión autenticada, límites de permisos, correo propio sin verificar, secreto incorrecto, replay, duplicidad, expiración, revocación y conservación del código. También comprobó la convivencia con una invitación por correo pendiente y que la reversión conserva un vínculo ya creado. El ensayo no constituye verificación del catálogo LAB.

Antes de aplicar, verificar el proyecto, el commit, las dependencias versionadas y las huellas de `SHA256SUMS`. Capturar la línea base de jugadores, rosters, vínculos, partidos y secuencias. Aplicar solo la transacción completa y verificar el COMMIT, las ACL y la conservación de filas. El archivo de reversión requiere autorización independiente. Suspende las dos RPC de V5.9, conserva las invitaciones privadas y las vinculaciones ya confirmadas, y deja disponible el flujo anterior por correo. Si se reactiva, renovar las invitaciones pendientes antes de volver a compartirlas.
