# Premios de bateo y pitcheo de SWL V5.9

## Criterio aprobado para el MVP de bateo

El MVP de bateo se decide con las cuatro categorías del Ranking Nacional: hits, jonrones, carreras impulsadas y promedio de bateo (AVE). Cada categoría pesa 25 %. Se reutilizan las cifras oficiales, las definiciones y la elegibilidad vigentes en el ranking. Embasado, slugging y carreras anotadas quedan fuera del cálculo del MVP de bateo.

- **Mensual.** Comparar los puestos del mismo período y territorio en las cuatro categorías. El puntaje conjunto define al líder del mes.
- **Anual.** Medir la consistencia de los resultados mensuales en esas cuatro categorías. En caso de empate, usar el resultado conjunto de los acumulados oficiales del año. Si persiste el empate, compartir el puesto.
- **Cobertura.** Mostrar las estadísticas registradas aunque falten créditos. Una comparación incompleta queda provisional. Un dato pendiente conserva su estado y queda fuera del cálculo oficial hasta que su crédito se verifique.

La propuesta `ranking-bateo-v2` se prepara en `mvp_bateo_ranking.sql`. Convierte los puestos de cada categoría a una escala común de 0–100, con el mismo valor para puestos empatados. Usa el mínimo de participación del AVE mensual (2.5 apariciones por juego). En el anual, cada mes con clasificación aporta el mismo peso y un mes sin puesto para el jugador no aporta puntos. Los candidatos con CI pendiente siguen visibles en la comparación y quedan pendientes de puntaje. La propuesta habilita el cálculo provisional y deja la oficialización sujeta a autorización y a las validaciones existentes.


## Reglas candidatas

SWL calcula dos clasificaciones por período y territorio. MVP de bateo y Pitcher destacado tienen ganadores independientes. El período es un mes o un año calendario en hora dominicana. Solo cuentan partidos oficiales y créditos vigentes. Nacional incluye todos los equipos elegibles. Provincia suma los créditos obtenidos para equipos de esa provincia. Municipio limita el mismo cálculo a ese municipio y es opcional. Los equipos sin municipio asignado pueden contar en su provincia y en Nacional.

| Bateo | Peso candidato |
| --- | ---: |
| Porcentaje de embasado | 30% |
| Slugging | 30% |
| Impulsadas por aparición al plato | 20% |
| Carreras anotadas por aparición al plato | 20% |

### Estadísticas de «Pitcher destacado»

La app y el Backoffice deben comparar los créditos oficiales del mismo Box Score y período. Mostrar efectividad (ERA), WHIP, carreras limpias (CL), ponches (K) y entradas lanzadas (IP). Los hits y boletos permitidos respaldan el WHIP.

- **ERA.** Multiplicar las carreras limpias por la base de entradas que aplica el motor de SWL y dividir por las entradas lanzadas. Usar la misma base para todos los candidatos del grupo.
- **WHIP.** Dividir los hits y boletos permitidos entre las entradas lanzadas.
- **CL y K.** Mostrar los totales acreditados al lanzador. Las carreras limpias contribuyen al puntaje a través de la efectividad. Mostrar los ponches totales y usar los ponches por entrada en la fórmula candidata descrita abajo.
- **IP.** Calcular desde los outs acreditados. Cada out equivale a un tercio de entrada.
- **Cobertura.** Si faltan carreras limpias, mostrar pendiente en CL y ERA. Mostrar el WHIP y los ponches si sus créditos están completos. Un cero requiere un registro completo que lo respalde.

Los pesos y mínimos que siguen corresponden al ensayo de SWL. Su uso para una premiación oficial sigue pendiente de aprobación.

| Pitcheo | Peso candidato |
| --- | ---: |
| Efectividad, menor es mejor | 35% |
| Hits y boletos permitidos por entrada, menor es mejor | 30% |
| Ponches por entrada | 20% |
| Entradas lanzadas | 15% |

Los hits, dobles, triples y jonrones ya intervienen en embasado y slugging. La tarjeta puede mostrar esos totales sin darles un segundo peso adicional. Las entradas lanzadas se calculan desde outs registrados. La efectividad se compara con la misma base de entradas para todo el grupo. Cuando falte cobertura de alguna métrica, la clasificación provisional señala los datos pendientes y el cierre exige resolverlos. Un dato ausente no equivale a cero.

Para comparar métricas con unidades distintas, cada una otorga de 0 a 100 según la posición relativa en el mismo grupo elegible. Los valores empatados reciben el mismo percentil, calculado con el promedio de las posiciones empatadas. Un grupo de un único candidato recibe 100 en cada indicador completo. Los pesos anteriores producen un puntaje entre 0 y 100. Se ordena con precisión completa y se redondea solo al mostrar.

## Participación y desempates

Para calibrar con datos sintéticos, ensayar en bateo un mínimo de 3 partidos y 2.5 apariciones al plato por partido jugado. Para pitcheo, ensayar un mínimo de 3 apariciones como lanzador y 27 outs acreditados. Los mismos mínimos sirven de base para el período anual hasta evaluar distribuciones de ambos períodos. Son parámetros candidatos, sujetos a validación antes de una premiación.

En bateo, desempatar por embasado, slugging y apariciones al plato. En pitcheo, desempatar por efectividad, corredores permitidos por entrada y outs acreditados. Si persiste el empate, conservar el puesto compartido. El resultado oficial identifica ganadores compartidos.

## Aplicación y Backoffice

- Mostrar líderes provisionales en Inicio de Mánager, Pelotero y Fanático. Abrir el Top 5 con selector de período, premio y ubicación.
- Guardar al cierre la versión de las reglas, filtros, candidatos, puntajes y datos de respaldo. Una corrección posterior genera una revisión con historial.
- Generar desde ese mismo resultado la tarjeta de ganador y del Top 5. Incluir foto aprobada si existe, estadísticas, período, zona y logo oficial SWL. El patrocinador solo añade su identificación visual.
- Verificar que los tres roles y el Backoffice coincidan para la misma revisión. Ensayar empates, pocos participantes, cambios de equipo, eventos revertidos, datos de pitcheo incompletos y cierres repetidos.

El alcance de este archivo es una propuesta de cálculo. Los pesos y cortes candidatos no designan ganadores oficiales.


## Comparación de pitcheo sin publicación

`preparePitchingComparison` y `preparePitchingComparisonFromPages` reúnen los créditos de la misma proyección Dart del Box Score y devuelven `rows: [{playerId, stats}]` y `pendingTeamGames`. Las estadísticas son exactamente las usadas en el publicador; también incluyen lanzadores por debajo del mínimo de participación y aquellos con outs desconocidos, sin inventar ceros ni calcular un ganador. Los filtros territoriales, el período dominicano, la certificación del pelotero y la validación de páginas se comparten con el publicador. La comparación es interna: el servidor debe resolver nombres autorizados a partir de los IDs dentro de su sesión administrativa y entregar las filas al Backoffice. No reemplaza todavía la RPC SQL instalada ni realiza escrituras. La conexión a LAB queda pendiente de autorización independiente. Pruebas sintéticas: `node --test comparacion_pitcheo.test.mjs`.


## Piloto interno

[Acceso mínimo y procedimiento de vista previa/publicación provisional](piloto_actor/README.md). Propuesta no instalada; requiere ensayo aislado, autorización LAB y activación temporal independientes.
