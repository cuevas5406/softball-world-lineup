# Propuesta 101 · Publicidad comercial de V5.9 LAB

Destino previsto: `wgeziptdoabyicufnrfk`. La instalación requiere autorización independiente. La transacción aborta si la proyección de la propuesta 97 difiere de los puntos de integración esperados.

- Se reutilizan el editor, MFA, la sesión y los permisos existentes, el calendario, las zonas, los dos espacios y sus imágenes. La propuesta no cambia registros de campañas, activos ni destinos.
- El contrato guarda un objetivo por espacio, intervalo mínimo de impresiones acreditadas por sesión, exposición de rotación y orden de prioridad. Un código común permite ver cumplimiento agregado de banner y carrusel y publicar cada espacio por separado.
- En la app se mide desde la imagen decodificada, con el 50 % visible durante al menos un segundo continuo, la ruta activa y la app en primer plano. Un toque válido se envía por separado. El servidor valida la vigencia, exige sesión y limita impresiones acreditadas por intervalo. Un identificador evita contar reintentos duplicados por vista y tipo. La telemetría depende de las señales del cliente y no constituye verificación independiente contra fraude o visibilidad en todos los dispositivos.
- Solo el ámbito de publicidad con AAL2 puede leer informes. El informe separa impresiones, clics y objetivo. El registro no incluye coordenadas, tokens ni datos del perfil. Las vistas sin sesión o que no consiguen registrar el evento quedan fuera del informe.
- AdMob de prueba conserva su opción de compilación. Los anuncios existentes siguen el flujo editorial y la segmentación vigente.

## Pruebas previas a autorizar

En clon LAB aislado, verificar las precondiciones de 93 y 97 y la proyección antes y después sin editar campañas reales. Cotejar imagen, destino, vigencia y alcance de CrediGo, Alex Mono y Cuevas Burger. Probar edición y publicación sintéticas en ambos espacios, agregación del paquete, rechazo sin MFA y con ámbito incorrecto, rechazo de escritura para anónimo, concurrencia y deduplicación, caducidad, intervalos, clic antes del umbral e imposibilidad de leer la tabla directamente. Confirmar que un anuncio fuera de pantalla, no decodificado o en segundo plano no se informa. Conservar bitácora para conciliación; el rollback de aplicación debe desactivar las RPC de informe y eventos y restaurar la proyección previa sin eliminar mediciones.

El SQL no se ha ejecutado. Antes de solicitar instalación, ensayar también la compatibilidad exacta con `pg_get_functiondef` del LAB y aprobar retención de la telemetría.
