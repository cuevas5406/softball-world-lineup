# Propuesta 101 · Publicidad comercial de V5.9 LAB

Destino previsto: `wgeziptdoabyicufnrfk`. La instalación requiere autorización independiente. La transacción aborta si la proyección de la propuesta 97 difiere de los puntos de integración esperados.

- Se reutilizan el editor, MFA, la sesión y los permisos existentes, el calendario, las zonas, los dos espacios y sus imágenes. La propuesta no cambia registros de campañas, activos ni destinos.
- El contrato guarda un objetivo por espacio, intervalo mínimo de impresiones acreditadas por sesión, exposición de rotación y orden de prioridad. Un código común permite ver cumplimiento agregado de banner y carrusel y publicar cada espacio por separado.
- En la app se mide desde la imagen decodificada, con el 50 % visible durante al menos un segundo continuo, la ruta activa y la app en primer plano. Un toque válido se envía por separado. El servidor valida la vigencia, exige sesión y limita impresiones acreditadas por intervalo. Un identificador evita contar reintentos duplicados por vista y tipo. La telemetría depende de las señales del cliente y no constituye verificación independiente contra fraude o visibilidad en todos los dispositivos.
- Solo el ámbito de publicidad con AAL2 puede leer informes. El informe separa impresiones, clics y objetivo. El registro no incluye coordenadas, tokens ni datos del perfil. Las vistas sin sesión o que no consiguen registrar el evento quedan fuera del informe.
- AdMob de prueba conserva su opción de compilación. Los anuncios existentes siguen el flujo editorial y la segmentación vigente.

## Ensayo aislado sujeto a autorización

En clon LAB aislado, verificar las precondiciones de 93 y 97 y la proyección antes y después sin editar campañas reales. Cotejar imagen, destino, vigencia y alcance de CrediGo, Alex Mono y Cuevas Burger. Probar edición y publicación sintéticas en ambos espacios, agregación del paquete, rechazo sin MFA y con ámbito incorrecto, rechazo de escritura para anónimo, concurrencia y deduplicación, caducidad, intervalos, clic antes del umbral e imposibilidad de leer la tabla directamente. Confirmar que un anuncio fuera de pantalla, no decodificado o en segundo plano no se informa. Conservar bitácora para conciliación; el rollback de aplicación debe desactivar las RPC de informe y eventos y restaurar la proyección previa sin eliminar mediciones.

## Dependencias y retención

- Propuesta 93 y proyección 97 sin divergencias, función de capacidades del Backoffice con ámbito de publicidad y MFA AAL2, Auth Supabase y `pg_cron` habilitado. El rol instalador debe poder crear objetos en `swl_private`, reemplazar la función de proyección y programar el trabajo cron como un rol con permiso para ejecutar la purga.
- Cada inserción aceptada actualiza el total mensual UTC de forma atómica. Los reintentos y los eventos rechazados no afectan los totales. El informe usa el mes actual y los 23 previos, sin incluir identificadores de sesión ni de vista. Crear un nuevo registro editorial para un nuevo contrato comercial si se desea mantener separados sus objetivos y resultados.
- Los eventos individuales vencen tras 90 días. La purga programada cada 15 minutos elimina los vencidos y los totales anteriores a la ventana de 24 meses naturales, incluido el actual. El informe aplica la ventana de meses aunque el trabajo se demore. Verificar que cron registra una ejecución exitosa y medir desfase. El historial de copias de seguridad de la plataforma se rige por su propia retención.
- Ocultar y mostrar la misma tarjeta conserva su identificador de vista. Al reconstruir la tarjeta, la caché del cliente y el candado transaccional del servidor aplican el intervalo por campaña y sesión. Una nueva exposición completa después del intervalo puede acreditarse. La descarga del contenido por sí sola genera cero impresiones.

## Reversión

Ejecutar `reversion.sql` en una transacción, previa autorización. Restaura la proyección 97 con guardas, retira las RPC nuevas y el validador de cambios comerciales. Preserva campañas y el histórico privado hasta su vencimiento. Cron permanece activo para que los plazos se cumplan. Antes de reinstalar 101 tras la reversión operativa, preparar una migración que reutilice las tablas privadas y el trabajo existentes. Verificar la reversión y la limpieza de datos sintéticos en el clon antes de autorizar la instalación en LAB.
