# Módulo Pelotero V5.8

El punto de partida es [b2b43b7](https://github.com/cuevas5406/softball-world-lineup/commit/b2b43b7b21b92f096d45d02e168df35dbe854333), que preserva los créditos históricos comprobados y deja las tasas indeterminadas cuando falta evidencia.

| Vista | Datos y recorrido |
| --- | --- |
| Inicio | Ficha vinculada, foto, número, código, posiciones y equipo oficial. Tarjetas de bateo y pitcheo del filtro actual y accesos a las cinco vistas y a la tarjeta. |
| Estadísticas | Semana, mes, año e histórico, con fecha de referencia y equipo representado. Usa `SwlAccumulatedStats` y el Box Score oficial. La defensa individual solo presenta métricas con evidencia y explica los símbolos de incertidumbre. |
| Agenda | Próximos y activos de equipos actuales y resultados oficiales con participación comprobada. El encuentro activo abre la pizarra de solo lectura. Fecha de próxima cita visible cuando los permisos vigentes permiten leer el reto. En su ausencia se muestra «Fecha por confirmar». La vista queda separada para futuras competencias. |
| Equipos | Afiliaciones vigentes de la ficha y participación histórica por equipo representado. Los equipos con correspondencia única muestran código y logo y abren su filtro. La RPC vigente identifica las afiliaciones por nombre, por lo que un nombre ambiguo conserva el rótulo sin atribuir código o logo. |
| Perfil | Datos personales y deportivos vinculados. Conserva la edición de foto y biografía y el menú general de roles. |
| Tarjeta | Vista previa con foto o avatar, marca, equipo de origen, dorsal y código. Se captura como PNG el rendimiento del período y del equipo seleccionado. Android permite seleccionar WhatsApp en el panel de compartir. |

Una lectura paginada del historial oficial se comparte en las vistas. Semana, mes, año y equipo se aplican a ese historial mediante el filtro del motor. Afiliaciones y agenda se cargan al abrir las vistas que las necesitan. El gesto de actualizar renueva los datos. Los errores conservan un camino de reintento.

## Verificación visual

La prueba de widgets `test/swl_player_hub_test.dart` recorre la navegación, cambia el período y el equipo representado, abre el Box Score desde el historial, abre un encuentro activo y verifica la vista previa de la tarjeta. Comprueba también la reutilización de las lecturas al cambiar de vista.

El workflow de pruebas sin APK exporta PNG con prefijo `pelotero-` dentro del artefacto `muestras-box-score`. Las capturas proceden del Flutter real en tamaños de teléfono y tablet con un fixture de prueba que permite reproducir el diseño. La app obtiene sus datos de la ficha vinculada y las fuentes oficiales. El envío a WhatsApp y la validación de sesión en dispositivos físicos se registran por separado.

## Refinamiento visual

- La selección usa amarillo SWL en navegación, filtros y pestañas. Inicio y Perfil comparten una cabecera con foto o iniciales, equipo, dorsal, código y posiciones.
- Estadísticas separa Bateo, Pitcheo y Defensa. Con tres o más valores oficiales exactos en el filtro, muestra AVE o ERA por partido según la pestaña. El historial y el Box Score permanecen disponibles. Los gráficos reutilizan la salida del motor para cada juego y excluyen guiones y mínimos.
- Agenda presenta estados, logos y resultados en tarjetas. Equipos distingue afiliación oficial, refuerzos e historial por club. Las vistas usan dos columnas cuando hay ancho suficiente. La tarjeta compartible conserva el período y la leyenda de incertidumbre.
- El exportador visual carga explícitamente Material Icons porque el renderizador de pruebas sustituye las fuentes por defecto. El artefacto de CI incluye vistas de las cinco pantallas, las tres pestañas estadísticas y la tarjeta en teléfono y tablet. La prueba comprueba el logo SWL decodificado en la tarjeta y los reemplazos visuales cuando la ficha o el equipo carecen de imagen. Las fotos y los logos de equipos reales se verifican en los dispositivos con sesión.

### Revisión de capturas

La prueba visual exporta 16 PNG desde los widgets Flutter. Incluye las cinco pantallas, las tres pestañas de Estadísticas y la tarjeta en 412 × 875 y 850 × 1000 píxeles lógicos. Usa datos de prueba aislados y conserva las fuentes de datos del módulo. Antes de capturar la tarjeta en cada tamaño, espera la decodificación del logotipo SWL y comprueba los píxeles del recurso cargado mediante `RawImage`.

Los iconos Material de navegación se renderizan con la fuente real cuando se exportan las capturas de prueba. El escudo y las iniciales que aparecen cuando falta una imagen son los reemplazos previstos por el módulo. La comprobación física de fotos y logos de cuentas reales se hace por separado.

En la revisión de los PNG se aisló otro cuadrado en el símbolo «≥». La fuente de texto de las capturas carece de ese glifo. La vista y las capturas cargan el respaldo `SwlMath` a partir de la fuente matemática que ya incluía SWL.
