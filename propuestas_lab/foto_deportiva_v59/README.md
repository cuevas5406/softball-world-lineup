# Foto deportiva pública · SWL V5.9 · candidata
Decisión del arquitecto: la foto deportiva autorizada, nombre, código SWL, equipo y estadísticas son datos deportivos visibles en SWL. Cédula y demás datos personales permanecen restringidos. El uso documental para competiciones exige un flujo separado autorizado; no está incluido aquí.

## Alcance
- El retrato privado actual se conserva, sin copiarlo ni cambiar su permiso. La foto deportiva se selecciona explícitamente desde el perfil de la identidad acreditada y elegible; se retira desde el mismo perfil.
- Almacenamiento privado existente, ruta deportiva nueva con identificador y nonce, firma de 300 segundos, acceso únicamente autenticado. No se hace público el bucket ni se devuelve ruta privada de perfil.
- Consumidores: directorio, rankings de bateo, MVP y pitcher, Top 100 y tarjetas/PNG de Backoffice. Se conserva identidad, revisión, clasificación, cálculo, y el recurso anterior cuando fue autorizado por un contrato independiente.
- Flutter se mantiene desactivado por defecto (`SWL_SPORTS_PHOTO_ENABLED`); Backoffice consulta por ID exacto y falla a iniciales o recurso previamente autorizado si el nuevo contrato no está instalado.
- El ejemplo SWL-0019 tiene foto privada pero no autorización deportiva verificada, por eso no se debe mostrar automáticamente. Una cuenta sintética elegible y una foto propia autorizada serán el control positivo.
- No se modificó LAB, producción, ni se generó APK. Los guiones SQL son candidatos sin ejecución. No activar el cliente ni publicar una nueva vista hasta completar pruebas autorizadas.

## Puertas de aceptación
1. Ensayo de instalación y reversión aislado, con esquema y políticas reales reproducidas sin datos personales; la tabla de autorización debe conservarse de forma restringida al revertir.
2. Inspeccionar todos los GRANT, RLS y políticas preexistentes de storage, vistas y RPC: la política agregada no puede ampliar acceso a objetos privados o permitir que usuarios ajenos escriban/actualicen/borren imágenes. Denegar anónimo, identidad ajena, objeto no autorizado, identidad no acreditada, revocada u oculta; verificar rutas exactas, tamaño/tipo, autorización nula y ataque de sustitución.
3. Simular cambio de usuario, concurrencia de reemplazo/retiro, intentos de utilizar foto privada, objeto ausente, rutas cruzadas, credenciales caducadas y eliminación. Confirmar que nunca se exponen cédula, teléfono, dirección u otros datos privados.
4. Verificar una foto JPEG autorizada de prueba en perfil, seis categorías de premios/rankings y tarjeta PNG. Probar iniciales ante ausencia o error, no alterar estadísticas ni clasificación. Validar metadatos de imagen para evitar exponer información privada; firma por máximo 300 segundos, revocación impide nuevas firmas; los enlaces ya emitidos pueden seguir válidos hasta caducar y PNG compartidos no se pueden recuperar.
5. Solo tras ensayo satisfactorio, autorización independiente de instalación LAB y validación en LAB, activar cliente y consolidar APK. No usar cuentas o fotos reales como fixture sin autorización.

## Riesgos pendientes
- Las políticas de almacenamiento son aditivas; validar las políticas existentes antes de dar por seguro el contrato.
- El control de firma/longitud JPEG no sustituye validación real del archivo, incluyendo metadatos y decodificación.
- Puede quedar objeto no autorizado tras timeout de subida o revocación; no borrar a ciegas. Evaluar limpieza restringida y reconciliación de objetos sin registros.

## Evidencia del ensayo aislado autorizado · 29/12/2026
- Commit del ensayo: `4a0dc6cfefb057e4be40820c377c7f21b459605e`.
- GitHub Actions: https://github.com/cuevas5406/softball-world-lineup/actions/runs/52528893832 (éxito). PostgreSQL 17.12 en contenedor desechable, base sintética `swl_photo_fixture`; sin credenciales ni conexión a LAB.
- Instalación SHA-256: `bfb4bd74f6ff89a87ec758e1fdf775fca25795b02530be6af66c78280a6b16c1`.
- Reversión SHA-256: `a2fc08e9e20691477417fd267ac41384e066f7c134c1c92eda0473b67e8dee81`.
- 51 comprobaciones PASS, incluidas concurrencia real con dos conexiones (conflicto 40001), cambios/retiro, perfiles ocultos y revocados, rechazo de identidad ajena/acceso anónimo, inmutabilidad de ruta autorizada y reversión conservadora. Se utilizó la función de elegibilidad exacta de la propuesta 57. Se incluyó una política deliberadamente permisiva sobre el nuevo prefijo para demostrar que las guardas restrictivas lo protegen. Primer ensayo detectó un error de delimitación SQL; se corrigió y el segundo ensayo pasó.
- Reversión conserva el registro privado archivado y bloquea el prefijo deportivo a roles cliente mediante una guarda restrictiva. Reinstalación tras revertir requiere un procedimiento específico (no reactivar autorizaciones archivadas automáticamente).
- Pendiente: cotejo de políticas y dependencias del catálogo LAB real; la simulación no verifica Storage HTTP, firma efectiva, bytes de imagen ni metadatos reales. Prueba de foto autorizada en LAB antes de activar Flutter o distribuir APK. Instalación LAB requiere autorización independiente sobre los hashes indicados. No se ejecutó SQL en LAB/producción.

## Instalación LAB autorizada · 29/12/2026
- Proyecto exclusivo `wgeziptdoabyicufnrfk`, PostgreSQL 17.11; se cotejaron el SHA-256 ya ensayado, las dependencias, 8 políticas anteriores, bucket privado JPEG 2 MiB, ausencia de objetos en el prefijo deportivo y función de elegibilidad real (contiene excepción de identidades sintéticas LAB).
- Migración `swl_v59_foto_deportiva_autorizada` aplicada correctamente. Verificación posterior: tabla RLS activa, 3 RPC, 8 políticas nuevas (5 restrictivas), 8 preexistentes preservadas, anónimo sin ejecución, cliente y service_role sin SELECT directo. Sin autorizaciones nuevas ni fotos copiadas.
- Antes/después: 27 partidos, 630 eventos, 32 alineaciones, 26 turnos, 36 peloteros, 1 identidad y 2 objetos de fotos privadas. Verificación SQL con identidad sintética: estado elegible, ruta pública nula y consulta deportiva vacía; anónimo denegado. Ningún dato personal devuelto.
- Advisor: 1 INFO por tabla privada con RLS sin política directa (intencional) y 3 WARN por RPC autenticadas SECURITY DEFINER (intencionales con controles explícitos); revisar https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable. No se considera auditoría global concluida.
- El cliente continúa desactivado por defecto. Se añadió re-encodificación de píxeles sin metadatos en Flutter y pruebas; no se ha generado APK. Aún falta prueba HTTP real de Storage/signado y tarjetas PNG con foto elegida explícitamente desde sesión sintética en LAB. La vista previa anterior no incorpora este código; no se ha publicado nueva vista. No se modificó producción.

## Vista previa LAB y compilación consolidada · 29/12/2026
- Flutter: 514 pruebas aprobadas + 1 omitida y 3 específicas de foto, con eliminación de metadatos, en https://github.com/cuevas5406/softball-world-lineup/actions/runs/52529743931.
- APK V5.9.0+15: commit `7d6a7f864de3178ed76b0598b43395b493ff0c6f`, ejecución https://github.com/cuevas5406/softball-world-lineup/actions/runs/52532913241. Gate de foto deportiva activado exclusivamente en LAB. Referencia +14: ejecución 52451192542, SHA-256 APK `2dd79e933ea826882c295276426bafb3ccb2a5708eaa77c3a87c409979b647b7`. Firma permanente LAB preservada. Estado de la compilación al registrar: en curso, no certificada aún.
- Backoffice empaquetado en commit `1b5f4c5a88384c11af9f250c01949e6b03c5c94f`; incluye sports-photo.mjs y SDK local verificado. ZIP SHA-256 `a720268027c325b862e06dbd6e397167c61974ce7fcae460f395ff6f8ce369ba`. Vista previa independiente desplegada correctamente: https://foto-deportiva-1b5f4c5.swl-backoffice-lab.pages.dev/ ; verificado arranque hasta pantalla de ingreso, no sesión real ni MFA. Sin modificar alias fijo LAB ni producción.
- Ensayo Chromium de PNG firmado con UUID realista, foto única autorizada de bateo/pitcheo, retiro y exportación: https://github.com/cuevas5406/softball-world-lineup/actions/runs/52533390748, aprobado. Servicios y foto simulados; falta la validación física de la subida y firma real con cuenta LAB y selección deliberada de imagen deportiva de prueba.
