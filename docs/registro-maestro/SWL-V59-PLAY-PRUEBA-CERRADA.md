# SWL V5.9 · Prueba cerrada de Android

## Antes de abrir la pista

- La creación de la cuenta está prevista para el 30 de diciembre de 2026. Confirmar la verificación de la cuenta y la disponibilidad de la pista en Play Console.
- Reunir 15 a 18 probadores para cubrir el mínimo de 12 de una cuenta personal nueva. Cada persona usa el correo de Google Play con el que aceptará la invitación. Mantener la lista de correos fuera del repositorio.
- Usar la APK LAB 5.9.0+13 firmada para la última prueba en dispositivos. El conteo de Google comienza al alcanzar el mínimo de inscritos en la prueba cerrada y exige 14 días consecutivos. Guardar la fecha que muestre Play Console. [Requisito de prueba cerrada](https://support.google.com/googleplay/android-developer/answer/14151465)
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

Consulta la Agenda, el historial, el Box Score y las estadísticas oficiales. Desde Fanático puedes seguir los partidos habilitados en vivo. Explora el Ranking Nacional por hits, jonrones, impulsadas o promedio de bateo y comparte el puesto de un pelotero.

**Capturas por preparar:** Inicio de Mánager, pizarra con jugada de prueba, Box Score, Agenda de Fanático y Ranking Nacional. Usar datos de demostración y comprobar que el contenido de la ficha respalde la versión enviada.
