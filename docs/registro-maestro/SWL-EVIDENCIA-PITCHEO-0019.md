# Evidencia de pitcheo acumulado de SWL-0019

LAB `wgeziptdoabyicufnrfk`, consulta de solo lectura. Ficha Prueba Pitcher Jodones A, dorsal 91, UUID deportivo `f47eaac2-5c7c-46eb-8d4a-5c14d759c4f8`. Equipo representado Los Jodones, UUID `49ebe1db-5f0c-4a2d-ae19-3fdc854b6760`.

## Diagnóstico reproducible

1. Buscar la ficha por `players.universal_id` y resolver su cuenta en `swl_private.player_identity`. Dentro de una transacción de solo lectura, usar el contexto de la ficha para consultar `swl_v58_stats_page` y seguir el cursor hasta terminar. LAB devuelve siete partidos oficiales en dos páginas.
2. Para cada juego comparar el JSON del perfil, descontando la clave adicional `evidence`, con `swl_v57_spectator_box_source(game_id)` en el mismo contexto. Los siete coinciden. Cruzar alineaciones, cambios y filas de pitcheo con el UUID, y emparejar eventos y créditos por versión. Excluir versiones revertidas por `UNDO_OUT`.
3. Filtrar del 25 de noviembre a las 00:00 al 1 de diciembre a las 00:00 en RD y por Los Jodones. LAB devuelve los cuatro partidos modernos de la tabla. Desde el 1 de diciembre a las 00:00 en RD devuelve cero. El filtro SQL de equipo busca candidatos por local o visitante. Flutter verifica el equipo efectivamente representado, por lo que la selección de Los 300 excluye estos registros del jugador.
4. El acumulador convertía vacíos de un solo partido en guiones para el período completo. Aplicaba también la falta de evidencia de una defensa a encuentros donde el jugador no lanzó. La RPC ya está instalada, devuelve el UUID correcto y conserva el Box Score. La corrección está en el agregado Flutter y reutiliza la atribución de carreras y evidencia del SWL Core Engine.

## Comparación por partido

Las fechas son de República Dominicana. IP se expresa como entradas y outs. BF cuenta apariciones terminadas registradas, incluidas las llegadas por error. Los valores de la tabla son créditos comprobados en las filas enlazadas y en la secuencia de jugadas. Un guion denota falta de evidencia suficiente. La columna CL conserva un mínimo cuando el historial permite más de una reconstrucción.

| Partido | Fecha | Evidencia del #91 | Filas | IP | H | C | CL | BB | K | HR | BF | ERA | WHIP |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| SWL-512231 | 20 nov | Alineación P con su UUID. Sin cambios ni filas de pitcheo de ninguno de los dos equipos. Los hits y outs del historial carecen de asignación verificable en el Box Score. | 0 | — | — | — | — | — | — | — | — | — | — |
| SWL-378859 | 26 nov | Abridor. Sencillo en v3. Sale en v5 y el corredor heredado es retirado en el DP v10. El pitcher que figura en la alineación final es un relevista posterior. | 1 | 0.0 | 1 | 0 | 0 | 0 | 0 | 0 | 1 | — | — |
| SWL-001542 | 28 nov | Abridor sin cambios. Doce outs, quince hits, catorce HR y quince carreras. | 27 | 4.0 | 15 | 15 | 15 | 0 | 0 | 14 | 27 | 22.50 | 3.75 |
| SWL-280507 | 29 nov | Abridor sin cambios. El DP v50 fue revertido en v51. Los dos outs del error v53 siguen vigentes. | 20 | 6.0 | 2 | 1 | — | 0 | 0 | 0 | 20 | — | 0.33 |
| SWL-978354 | 29 nov | Abridor sin cambios. La 7.ª incluye corredor fantasma y un corredor que llega por error. Hay cuatro carreras limpias documentadas por los tres HR y el corredor que anotó desde primera en el HR de la 1.ª. La atribución de las demás depende de la reconstrucción sin errores. | 26 | 6.0 | 5 | 7 | ≥4 | 0 | 0 | 3 | 24 | — | 0.83 |

SWL-095994 y SWL-929159 están en el historial del perfil, sin evidencia de que SWL-0019 lanzara. La presencia como bateador o defensor no agrega ceros ni incertidumbre al total de pitcheo.

## Total comprobable para el período completo

Cinco apariciones documentadas, cuatro con filas individuales. Los créditos verificables de esas cuatro aportan 48 outs, 23 hits, 23 carreras, al menos 19 limpias, ningún BB ni K en las filas revisadas, 17 HR y 72 BF. Por el partido histórico incompleto, los acumulados deben preservar **IP ≥16.0, H ≥23, C ≥23, CL ≥19, HR ≥17 y BF ≥72**. BB y K quedan indeterminados para el histórico completo. ERA y WHIP también quedan indeterminados cuando faltan outs, CL, hits o boletos necesarios. En períodos completos se calculan como `18 × CL / outs` y `3 × (H + BB) / outs`, respectivamente. Los mínimos de CL en esta tabla son la evidencia conservadora y pueden subir si el motor demuestra una trayectoria adicional.

La regresión del acumulador cubre el historial mixto, el filtro por período y equipo, los juegos donde solo bateó, el relevo con corredor heredado, HR, BF y tasas sobre los conteos originales. La validación física del perfil en Android permanece pendiente.
