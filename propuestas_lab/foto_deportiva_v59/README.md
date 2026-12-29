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
