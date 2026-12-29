# SWL V5.9 — Prueba final LAB · 29/12/2026

Objetivo del arquitecto: concentrar las pruebas físicas el 29 de diciembre, antes de pasar a las pruebas de Google. Fecha objetivo de lanzamiento: 30/12/2026. Este documento es una hoja operativa, no certificación de cierre ni autorización de despliegue oficial.

## 28 de diciembre — preparación
- [x] Preflight de configuración exacta LAB aprobado en commit `94a8c7134fbd7b79f397bdc1bd48101e79f618c9`: [GitHub Actions 52384086763](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52384086763). 505 Flutter, 92 Python, 17 Node, apelaciones con flags desactivados y defensa desactivada aprobadas; SDK UMP nativo simulado solo en widgets. Verificar integración final posterior al corte y SDK real en dispositivo.
- [ ] Cotejar con la Agenda maestra los pendientes del resto de bloques, incluida la doble jornada (dos partidos con intervalo inicial de 3 h, habilitación anticipada si finaliza por KO/SKO y notificación). No dar por integrado lo que no se verificó.
- [ ] Cerrar el enlace seguro de la fuente canónica de pitchers y publicación provisional o identificarlo expresamente como bloqueador/función no certificada. No declarar ganador a partir de históricos incompletos.
- [ ] Consolidar un único corte APK LAB para ambos dispositivos, con firma permanente LAB existente; no compilar hasta coordinar el corte final. Mantener firma oficial separada y no tocar V5.7/V5.8.

## 29 de diciembre — pruebas de aceptación física
Usar exclusivamente LAB y partidos nuevos de prueba. Preservar los partidos y las identidades existentes. No borrar datos de LAB ni ejecutar SQL como parte de este recorrido.

| Orden | Prueba | Criterio de aceptación |
|---|---|---|
| 1 | Instalación/actualización de la APK consolidada | Mismo código de versión y firma LAB en teléfono y tablet; logo y arranque correctos; acceso y datos conservados al actualizar. |
| 2 | Roles y Agenda | Mánager, pelotero, fanático; desafío/agendado, permisos, notificaciones y visualización consistente. Doble jornada conforme al requisito, si está integrada; validar KO/SKO. |
| 3 | Motor deportivo y Realtime | Partido nuevo entre Los Jodones y Los 300; anotación de un sencillo, HR, impulsada, out/DP, asistencia, error, cambio de lanzador, carrera limpia/no limpia y Deshacer. Sincronía entre dispositivos; Box Score y acumulados conciliados; no otorgar créditos sin evidencia. |
| 4 | Premios y rankings | H, HR, CI, AVE, criterio MVP aprobado y estadísticas de pitchers EFE, WHIP, CL, K, IP. Comparar cada dato con el Box Score nuevo. Verificar elegibilidad y nulos frente a ceros. Top 100 según integración y reglas. |
| 5 | Backoffice y fanático | MFA, permisos, tarjetas/PNG, patrocinio opcional, estadísticas visibles de solo lectura, notificaciones, navegación y exportación WhatsApp. La [vista de prueba de pitchers](https://pitchers-1dbcb13.swl-backoffice-lab.pages.dev/) ya respondió con sesión real. |
| 6 | Cierre | Registrar fallo, dispositivo, versión, ID de partido y evidencia. Repetir solo el escenario afectado después de una corrección. No dar aprobado a fallos de seguridad, cálculos, sincronización ni funcionalidades obligatorias. |

## Paso posterior a Google
Solo después del resultado físico y la decisión de lanzamiento: preparar el corte oficial, comprobar configuración oficial limpia sin datos deportivos de prueba y firma oficial separada, y validar los requisitos vigentes de Google Play para la cuenta y el canal de pruebas. No cargar APK LAB como versión oficial ni eliminar datos sin autorización específica. No iniciar V6.0.



### Recorrido físico obligatorio: doble jornada r2 (LAB)

Servidor instalado y verificado con preservación de 14 retos, 27 partidos, 630 eventos y 1 identidad existente. Usar una jornada de prueba nueva entre los dos equipos autorizados; no cambiar los partidos históricos. En una APK LAB con `SWL_DOUBLE_AGENDA_ENABLED=true`:

1. En el mánager local, agendar contra el rival registrado. Verificar dos retos distintos, mismo estadio y segundo horario exactamente tres horas después. Enviar una vez; actualizar y confirmar que no se duplican.
2. En el mánager visitante aceptar los dos retos; verificar ambos en Próximos. Mantener un fanático independiente con seguimiento de equipos y permisos de notificación.
3. Preparar los dos partidos cuando corresponda, intentando iniciar el segundo antes de cerrar el primero: debe rechazarse. Anotar el primero hasta KO/SKO reglamentario. Comprobar el nuevo horario del segundo, el aviso de cambio en centro de notificaciones y, con dispositivo habilitado, la recepción push en fanático y mánagers.
4. Antes de iniciar el segundo, probar Deshacer del cierre no firmado cuando el motor lo permite: se restaura el horario anterior, sin perder la jugada/estadísticas. Finalizar nuevamente; comprobar que el segundo queda habilitado. Tras iniciarlo, el primero no debe reabrirse.
5. Registrar captura de ambos horarios y del aviso recibido, versiones de APK, códigos nuevos y resultado de cada dispositivo. No publicar ganadores de premios a partir de evidencia incompleta.

No equivale a entrega real confirmada mientras no se complete el recorrido. La regla no se habilita para producción ni para versiones anteriores.
