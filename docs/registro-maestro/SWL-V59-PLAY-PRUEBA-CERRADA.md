# SWL V5.9 · Prueba cerrada de Android

## Antes de abrir la pista

- La creación de la cuenta está prevista para el 30 de diciembre de 2026. Confirmar la verificación de la cuenta y la disponibilidad de la pista en Play Console.
- Reunir 15 a 18 probadores para cubrir el mínimo de 12 de una cuenta personal nueva. Cada persona usa el correo de Google Play con el que aceptará la invitación. Mantener la lista de correos fuera del repositorio.
- La APK LAB 5.9.0+20 es el corte funcional aprobado; no utilizarla como paquete de publicación. Utilizar el AAB oficial, firmado y autorizado, para la pista de prueba cerrada. El conteo de Google comienza al alcanzar el mínimo de inscritos en la prueba cerrada y exige 14 días consecutivos. Guardar la fecha que muestre Play Console. [Requisito de prueba cerrada](https://support.google.com/googleplay/android-developer/answer/14151465)
- Luego de verificar el certificado de carga y la configuración del entorno, generar el AAB de la prueba cerrada. Antes de distribuirlo, confirmar las URLs públicas de privacidad y solicitud de eliminación de cuenta, la ficha de seguridad de datos y las credenciales de revisión si Play las solicita.

## Partido de prueba en dos dispositivos de anotación

Usar el teléfono de Los Jodones y la tablet de Los 300 con sus cuentas de prueba. Si hay un tercer dispositivo disponible, abrir Fanático con una cuenta independiente y seguir el partido a la vez. Con dos dispositivos, hacer el recorrido de Fanático tras validar la sincronización entre mánagers. Usar un partido de prueba separado de los encuentros oficiales existentes.

| Rol | Acción | Resultado esperado |
| --- | --- | --- |
| Mánager A | Crear partido de prueba y compartir el PIN con Mánager B. | Aparece el partido y su rival correcto. |
| Mánager B | Unirse por PIN y comprobar que ambos ven la misma alineación y versión de marcador. | Coinciden equipos, entrada, outs y bases. |
| Mánager al bate | Registrar un sencillo. Con corredor en primera y cero outs, anotar el rodado de doble play con los toques 1B → 2B → 1B (3–4–3). | Dos outs, bases vacías y recorrido 3–4–3 en el historial. El 2B recibe el out en segunda y el 1B recibe el out en primera. |
| Mánager al bate | Tras deshacer, anotar un fly atrapado por el jardinero central y tiro a primera para retirar al corredor. | Dos outs. La atrapada y el retiro en primera quedan en el historial. |
| Mánager anotador | Pulsar Deshacer tras cada doble play y revisar historial, marcador y Box Score. | Ambos dispositivos recuperan el corredor en primera, cero outs, el turno y marcador previos. Los créditos revertidos dejan de computar en el Box Score. |
| Fanático | Abrir el juego habilitado y consultar su marcador e historial. | Ve la sincronización y sus permisos son de lectura. |
| Mánager y Fanático | Consultar Box Score e identificar las jugadas y estadísticas comprobables. | Las cifras coinciden con las jugadas vigentes. |

## Recorridos individuales

- **Primera sesión.** Registrarse, verificar el correo, iniciar sesión y saltar entre los roles a los que la cuenta tiene acceso.
- **Mánager.** Probar Provincia → Municipio en el formulario del equipo. Cambiar de provincia y verificar que se borra la selección previa. Registrar un equipo únicamente si forma parte del ensayo autorizado.
- **Fanático.** Ver carrusel y Agenda. Abrir Ranking Nacional, tocar Promedio (AVE), elegir Santo Domingo y abrir el cromito. Verificar que el texto al compartir conserve el ámbito provincial.
- **Pelotero.** Abrir perfil, estadísticas, tarjeta deportiva y ranking. Revisar que los nombres, hits, jonrones e impulsadas coincidan con los otros roles.
- **Publicidad en Fanático.** Confirmar que el banner se mantiene visible durante el cambio de imagen. Si hay campañas de prueba habilitadas, cotejar rotación, impresiones y clics con el Backoffice LAB.
- **Durante la prueba cerrada.** Mantenerse inscrito hasta que termine el plazo. Anotar versión, modelo de Android, rol, recorrido, resultado esperado y resultado observado. Si hay un fallo, adjuntar una captura sin credenciales, correos ni PIN de partidos reales.

## Borrador de ficha de Google Play

**Nombre:** Softball World Lineup

**Descripción breve:** Anota juegos de sóftbol en vivo y consulta marcadores, estadísticas y rankings.

**Descripción completa:**

Softball World Lineup te ayuda a organizar y seguir partidos de sóftbol desde Android. Crea encuentros, prepara la alineación y lleva el marcador jugada por jugada. Enlaza dos teléfonos con un PIN para seguir el mismo partido.

Consulta la Agenda, el historial, el Box Score y las estadísticas oficiales. Desde Fanático puedes seguir los partidos habilitados en vivo. Consulta rankings acumulados de bateo y pitcheo por período y ubicación, y comparte la tarjeta deportiva.

**Capturas por preparar:** Inicio de Mánager, pizarra con jugada de prueba, Box Score, Agenda de Fanático y Ranking Nacional. Usar datos de demostración y comprobar que el contenido de la ficha respalde la versión enviada.

## Expediente de lanzamiento · actualizado 29/12/2026 (República Dominicana)

**Decisión:** congelar funcionalidades V5.9. No iniciar V6.0. APK LAB +20 aprobada en dispositivo para tarjeta y exportación WhatsApp por el arquitecto. La preparación de Play es una fase distinta; no equivale a autorización de publicar, crear claves oficiales, operar producción ni ejecutar SQL.

### Base comprobada

- Corte Flutter `cc74a53e57f4ee1a462a8a8b4f5b50a4935ba6e4`; [CI LAB +20](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52647366657) SUCCESS: 536 Flutter, 92 Python, firma permanente LAB, arranque limpio y actualización desde +19; 87 avisos no fatales del analizador. [Registro de la aceptación física](https://github.com/cuevas5406/softball-world-lineup/commit/92c3097285a73943229d5cfd98f7143201892915).
- Paquete Android `com.softballworld.lineup.softball_world_lineup`; APK SHA-256 `3965b564adc74a37223fbe8fb346d8ff896515ebdbc4824434b9ea1efb920eba`. API objetivo **36**, confirmado en el log de la compilación. Inspección de la APK descargada y hash verificado: 12 bibliotecas ELF de arm64-v8a, armeabi-v7a y x86_64 con PT_LOAD mínimo >=16384 y entradas sin compresión alineadas a 16 KiB. Esta comprobación estática no acredita todavía el AAB oficial ni ejecución en dispositivo de 16 KB.
- Faltan evidencias físicas nuevas de orden de doble jornada, push real, sector con datos y ausencia de puesto de pitcheo no elegible. Mantenerlos en la prueba cerrada; no volver a jugar todos los partidos antes de preparar el paquete.

### Puertas obligatorias antes de distribuir

| Puerta | Situación y acción |
| --- | --- |
| Cuenta Google Play | El arquitecto prevé crearla el 30/12/2026; verificación de identidad, tipo de cuenta, dispositivo y acceso a consola pendientes. No asumir que está creada. |
| Firma oficial | Gradle ya permite firma LAB u oficial excluyentes. Verificar clave de carga oficial y huella por separado, decidir Play App Signing, custodiar respaldo y configurar secretos en entorno protegido. Nunca utilizar clave LAB ni imprimir secretos. |
| Paquete AAB | No generado. Preparar CI oficial con origen reproducible, versión 5.9.0 y código superior al publicado si ya existe; sugerir 21, sujeto al historial de Play. Impedir fallback a debug; detectar URL LAB, anuncios de prueba y credenciales de prueba; validar firma, paquete, API 36, ABI/alineación 16 KB y ejecución Android 16/16 KB del AAB. |
| Datos y servicios | Inventariar y validar entorno oficial separado de LAB: Supabase, RLS, Auth y recuperación, Realtime, Firebase push, Backoffice y publicidad. El manifiesto LAB usa App ID AdMob de muestra; decidir publicidad real autorizada o desactivarla expresamente en lanzamiento. No migrar datos sintéticos ni utilizar cédulas reales para probar. Revisar endpoints, dominios, límites, copias, recuperación y permisos; toda instalación SQL requiere autorización específica. |
| Privacidad y eliminación | En revisión estática del corte no se localizó un recorrido explícito para solicitar borrar cuenta ni enlace a política general dentro de Flutter. Bloqueo de publicación hasta identificar o implementar y verificar ruta interna y recurso web público de solicitud, autenticación, tratamiento de datos asociados y retención justificada. No confundir privacidad publicitaria con política general. No declarar cumplimiento sin prueba. Preparar la política con titular, contacto, categorías reales, exposición deportiva consentida, datos de identidad privados, terceros y retención; no inventar plazos ni datos del responsable. |
| Seguridad de datos y revisión | Completar declaraciones a partir de inventario real de datos/SDKs (Supabase, Firebase, AdMob si se habilita, fotos, ubicación solicitada, notificaciones, datos deportivos). Revisar publicidad, acceso restringido, clasificación, público objetivo y países. Cuenta de revisor dedicada con instrucciones de roles, datos sintéticos y acceso limitado; no usar credenciales del arquitecto. |
| Ficha comercial | Nombre Softball World Lineup, categoría Deportes propuesta, descripciones en español del apartado anterior; preparar icono oficial 512x512, gráfico 1024x500, capturas de teléfono y tablet con datos sintéticos, video promocional opcional. No mostrar documentos personales, fotos de personas sin permiso ni PIN reales. Verificar requisitos actuales de la consola. |
| Prueba cerrada | Si cuenta personal nueva, mínimo 12 probadores inscritos continuamente 14 días; reclutar 15–18. Si el mínimo se alcanza el 30/12, el día 14 sería aproximadamente 13/01/2027; depende de aprobación de la pista, hora de inscripción y confirmación de Console. Registrar retroalimentación y solicitud de acceso a producción; la publicación no es automática. |

### Recorrido por orden (sin expansión funcional)

1. Validar cuenta y registrar package id, entorno y firma de carga.
2. Resolver únicamente los bloqueos técnicos y de políticas (privacidad/eliminación, separación LAB/oficial, declaraciones, revisión). Validar con pruebas dirigidas; no incorporar funcionalidades deportivas nuevas.
3. Preparar ficha, URLs públicas verificadas y materiales promocionales. Revisar contenido ante el arquitecto.
4. Generar un solo AAB oficial de prueba cerrada y verificarlo. Subir solo con autorización explícita. Habilitar acceso a probadores y recopilar evidencias por rol.
5. Solicitar acceso de producción si aplica, revisar aprobación y efectuar publicación gradual únicamente cuando el arquitecto lo autorice.

Fuentes oficiales consultadas el 29/12/2026: [API objetivo](https://support.google.com/googleplay/android-developer/answer/11926878), [16 KB](https://developer.android.com/guide/practices/page-sizes), [firma](https://support.google.com/googleplay/android-developer/answer/9842756), [prueba cerrada](https://support.google.com/googleplay/android-developer/answer/14151465), [eliminación de cuenta](https://support.google.com/googleplay/android-developer/answer/13327111), [contenido para revisión](https://support.google.com/googleplay/android-developer/answer/9859455). Revalidar al presentar el AAB.
