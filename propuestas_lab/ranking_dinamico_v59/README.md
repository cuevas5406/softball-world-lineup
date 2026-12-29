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
