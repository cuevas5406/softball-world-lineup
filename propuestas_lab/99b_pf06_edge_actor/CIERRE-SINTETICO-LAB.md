# PF-06 · Piloto integral con datos sintéticos en LAB

Proyecto único `wgeziptdoabyicufnrfk`. Código Edge fijado en `f5d1639c4eaeee81ea6b44dcce97b86aa1d08ed9`, ruta `supabase/functions/swl-document-edge`. SQL 99B permanece instalado. Esta autorización propuesta acepta que una traza administrada pueda retener el verificador SCRAM. Cubre únicamente la credencial del rol dedicado durante el piloto sintético. La aceptación no alcanza a la contraseña administrativa, la clave documental ni producción.

## Autorización solicitada

> Autorizo exclusivamente en Supabase LAB `wgeziptdoabyicufnrfk` la habilitación temporal de LOGIN para `swl_pf99_edge`, el alta de su credencial exclusiva con vencimiento máximo de 24 horas, y la carga de `SWL_DOCUMENT_EDGE_DB_URL` y `SWL_DOCUMENT_EDGE_KEY` mediante un runner autorizado. Acepto el riesgo residual de retención del verificador SCRAM en trazas administradas de LAB durante el ensayo sintético.
>
> Autorizo el despliegue exclusivo de `swl-document-edge` desde el código fijado, las pruebas con datos sintéticos y, al cerrar o abortar el ensayo, el retorno del rol a NOLOGIN, la anulación de su contraseña, el cierre de sus conexiones y la retirada de los secretos del piloto. La recuperación del respaldo cifrado se conserva bajo custodia. No autorizo cambios en la contraseña principal, en SQL 99B ni en otros permisos, proyectos o funciones. No autorizo uso de documentos reales ni generación de APK.

## Ejecución automatizada propuesta

1. Vincular un runner de confianza a una conexión administrativa LAB ya custodiada y a una credencial de despliegue con los ámbitos mínimos disponibles. Designar quién custodia la identidad RSA de recuperación y dónde queda el respaldo externo. Limitar el piloto a cuentas y datos sintéticos. Cotejar que el proyecto y el host son LAB, el rol está en NOLOGIN y NOINHERIT, y los dos secretos no están previamente ocupados. Revisar la conectividad desde el runner y los permisos necesarios para limpiar al cierre.
2. En memoria, generar una contraseña aleatoria exclusiva y derivar el verificador SCRAM con una biblioteca PostgreSQL revisada. La operación de rol debe enviar solo el verificador en el formato estándar admitido por PostgreSQL, y limitar la vigencia mediante VALID UNTIL. Usar conexión TLS con certificado y nombre de host verificados. Las trazas de comandos, los mensajes devueltos al usuario y los artefactos del runner deben excluir contraseña, verificador, DSN y claves. El registro operativo contiene solo proyecto, rol, hora, resultado y código de error saneado. El runner debe detenerse antes de emitir el SQL si el rol, el proyecto o la huella del código difieren.
3. Validar con una conexión real del rol la identidad efectiva, TLS, ejecución de la envoltura 99B y rechazo de acceso directo a tablas y auxiliares. Generar la clave documental y el respaldo RSA-OAEP mediante el [ayudante existente](../../scripts/swl_stage_document_edge_key.py). Confirmar que una copia del respaldo permite recuperar un sobre AES-256-GCM sintético. Entregar los dos secretos mediante HTTPS desde el runner, sin imprimir valores, con alta serializada y comprobación por nombre. Si falla una etapa tras habilitar LOGIN, ejecutar la limpieza autorizada; comprobarla desde otra conexión.
4. Desplegar solo el worker fijado. Ejecutar canarios de autenticación, consentimiento otorgado, ausente y revocado, aislamiento entre equipos y actores, auditoría, rechazo de RPC anteriores y continuidad deportiva y de notificaciones. Comprobar que PostgreSQL recibe el sobre y que las trazas revisables no contienen el número sintético. Cerrar o revertir el piloto según lo autorizado. El cierre de conexiones es necesario además de expirar la contraseña, porque la expiración no corta conexiones que ya estén abiertas.

## Riesgo y límites

El verificador permite intentar adivinar la contraseña fuera de línea. La contraseña de alta entropía, su exclusividad y corta vigencia reducen la exposición. La credencial da acceso a la envoltura que confía en el actor acreditado por Edge. Un tercero que logre autenticarse con esa credencial podría presentar un UUID de actor directamente a la envoltura. Por eso el piloto se limita a documentos sintéticos, requiere una comprobación previa de privilegios y termina con revocación y cierre de conexiones. Escalar al arquitecto cualquier exposición observada de un secreto. La credencial del piloto no se reutiliza en producción.

El inventario previo encontró cero accesos efectivos de lectura o escritura a tablas en public y swl_private para el rol. En esos esquemas la envoltura documental es la única RPC ordinaria ejecutable por el rol; la otra entrada del catálogo es un event trigger. El worker existente verifica el certificado TLS y fija el destino a LAB. La prueba de conexión real, el runner administrativo y la custodia operativa siguen pendientes; el procedimiento de alta no se ha ejecutado.

## PF-20

La autorización de retiro reversible sigue vigente. LAB tiene cero designaciones. La ejecución necesita el cliente LAB con un mánager de pruebas para crear el reto por el flujo normal y una sesión real AAL2 para cada operador en Backoffice. La consulta de metadatos de Auth acredita el estado registrado de las sesiones, pero no entrega una sesión de cliente utilizable. Las altas temporales se dejan para el momento en que estén disponibles el reto nuevo y las sesiones de A y B.

## Runner preparado para autorización

Usar [el script de provisión](../../scripts/swl_provision_document_edge_lab.py) del commit `c19e68568233982134482b9d512de7fc0f05595e`, SHA-256 `a5002fc566c350452899c3a47d30c400f0eb459f204b81da97fc1083107bf40e`. El worker a desplegar sigue fijado al commit del apartado inicial. Cotejar ambas referencias por separado desde el runner.

El runner requiere Python con psycopg 3 y libpq disponibles, conectividad directa al host LAB, CA de confianza para verificar nombre y certificado, la conexión administrativa ya custodiada como `SWL_LAB_ADMIN_DSN` y autorización de lectura/escritura de secretos LAB mediante `SWL_LAB_MANAGEMENT_TOKEN`. Inyectar estos valores desde almacenamiento seguro del runner. Usar un solo operador durante la ventana del piloto. El script utiliza un candado PostgreSQL de sesión para serializar otras ejecuciones del mismo script; coordinar también cambios hechos por vías externas. La preparación RSA usa el ayudante existente y el material del custodio.

```sh
python scripts/swl_provision_document_edge_lab.py provision --project wgeziptdoabyicufnrfk --recipient RUTA_CUSTODIADA --backup RESPALDO_CIFRADO
python scripts/swl_provision_document_edge_lab.py cleanup --project wgeziptdoabyicufnrfk
```

Ejecutar la limpieza al cerrar o abortar la ventana. Tras un resultado incierto, usar la misma limpieza autorizada, corroborar NOLOGIN, sesiones cerradas y secretos ausentes desde la administración LAB y registrar el resultado. El despliegue se ejecuta por separado con el código fijado. Las cuatro pruebas locales con dobles aprobaron el destino fijo, la provisión sin incluir la contraseña en el SQL, el rechazo de nombres ocupados y la limpieza tras respuesta incierta de la API. TLS, permisos reales, secretos, limpieza y despliegue aún requieren un ensayo autorizado en LAB.

