# Ranking dinámico V5.9 — candidato parcial
No instalado, ni ejecutado en LAB. Independiente de la publicación de MVP.
Bateo: reutiliza la clasificación de H, HR, CI, AVE y los partidos OFFICIAL;
conserva empates y mínimos ya establecidos. Cada consulta recalcula el período.
Provincia/municipio se refieren al equipo deportivo de cada crédito, no al domicilio.
Límite: Top 5/10/20/50/100; un empate en el último puesto conserva a los empatados.
Pendiente: ensayo SQL aislado, fuente certificada de pitcheo (CL/ERA no están en
game_pitching), registro de sector deportivo del equipo (LAB no tiene columna
sector en public.teams), interfaz Flutter completa y Backoffice, y prueba física.
Nunca inventar CL o sector; nunca utilizar documentos ni dirección personal.

## Segundo candidato: pitcheo
`pitcheo.sql` y su reversión agregan una API paginada de solo lectura.
En Flutter se reutiliza el Box Score, incluida evidencia CL, y la fórmula ya
existente para premiar lanzadores (EFE 35, WHIP 30, K/IP 20, outs 15;
mínimo tres juegos y 27 outs). Datos no atribuibles se mantienen pendientes.
El filtro local determina equipo representado, no residencia. Las banderas de
bateo y pitcheo siguen desactivadas hasta validar SQL y permisos. La estrategia
de reconstruir partidos en el cliente requiere una prueba de carga nacional
antes de habilitarla; no se certifica escalabilidad para miles de peloteros.

## Tercer candidato: sector deportivo
Orden de ensayo e instalación (aún no autorizado ni ejecutado): sectores.sql,
bateo.sql, pitcheo.sql. Reversión: orden inverso. Los equipos sin sector
conservan participación nacional/provincial/municipal; no se inventan valores.
El mánager declara solo el sector del equipo en configuración, mediante RPC
con autorización y control de revisión. El ranking filtra créditos antes de
calcular los puntajes y posiciones, no después de recortar el Top 100.
El catálogo usa nombres declarados, normalizados en espacios y mayúsculas;
no es un catálogo oficial de barrios. No se guardarían datos de domicilios.
La reversión tras datos reales requeriría respaldar el catálogo primero.
