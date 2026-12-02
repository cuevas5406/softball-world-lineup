# Espacio publicitario SWL V5.8

El widget recibe campañas directas como datos y usa `SWL_SPONSOR_CAMPAIGNS` como configuración local opcional. Por defecto no hay patrocinador contratado configurado. Cada entrada admite `name`, `image`, `destination`, `starts`, `ends`, `enabled`, `scope` y `target`. Imagen y destino deben usar HTTPS. WhatsApp puede usar `https://wa.me/…`. Las fechas deben incluir zona horaria para evitar diferencias entre dispositivos. El inicio es inclusivo y el vencimiento exclusivo. El orden de la lista decide entre campañas válidas. El alcance general y por equipo se pueden usar hoy. Torneos y copas podrán entregar sus identificadores por el mismo mapa de alcances cuando existan.

El banner fijo de Google conserva 320 × 50 dp y se centra cuando sobra ancho. Para anchos menores se usa contenido local. El espacio solo aparece bajo Jugadas y se omite en paneles con altura insuficiente. Durante un encuentro activo se usa patrocinio estático o promoción sin enlaces. Al consultar un resultado oficial en lectura, un patrocinio elegible desplaza AdMob. Si falla la imagen, el contenido se resuelve de nuevo sin habilitar el enlace del patrocinador.

El APK LAB habilita `SWL_ADMOB_TEST_ENABLED=true`. El manifiesto y el banner usan exclusivamente identificadores de muestra de Google para Android. Antes de solicitar un anuncio, UMP actualiza y comprueba el consentimiento. Si requiere opciones de privacidad se muestra un acceso local. Un fallo de carga deja la promoción SWL. La configuración comercial requerirá registrar la app y su mensaje de privacidad en AdMob, revisar los avisos y reemplazar ambos identificadores deliberadamente. La captura automatizada usa respaldo local y no realiza solicitudes publicitarias reales.

Una futura administración remota puede suministrar la misma lista al widget desde Backoffice. Este corte requiere configuración de compilación para cambiar campañas y carece de métricas de clic propias. El almacenamiento y los permisos de publicación remota requerirán una propuesta por separado cuando se defina ese flujo.

Fuentes: [SDK de Flutter](https://developers.google.com/admob/flutter/quick-start) · [Consentimiento UMP](https://developers.google.com/admob/flutter/privacy) · [Ubicación de banners](https://support.google.com/admob/answer/6275335)

El workflow `SWL V5.8 LAB - ZIP y APK` construye exclusivamente en la rama de pruebas. El ZIP de fuentes incluye las dependencias fijadas. Las muestras incluyen el PNG de la pizarra con el espacio debajo del historial.
