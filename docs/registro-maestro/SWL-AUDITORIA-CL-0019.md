# Auditoría de carreras limpias de SWL-0019

Revisión de solo lectura del código Flutter y de la evidencia histórica ya registrada. No se reconsultó LAB ni se ejecutó SQL. La APK reportada muestra «≥20 CL» para el histórico y «≥5 CL» en SWL-978354.

| Partido | Registro y reconstrucción | Crédito defendible |
| --- | --- | --- |
| SWL-512231 | El #91 figura como abridor, pero la planilla histórica carece de eventos individuales de pitcheo que permitan asignar las carreras. | Desconocido |
| SWL-378859 | El corredor heredado del sencillo v3 salió por doble play v10 después del relevo v5. | 0 CL para el #91 |
| SWL-001542 | Quince carreras en la secuencia de hits y jonrones, sin error que afecte el crédito del #91 en la evidencia auditada. | 15 CL exactas |
| SWL-280507 | Una carrera permitida. Se revirtió el doble play v50 en v51. El error v53 no basta para certificar el crédito de CL. | Desconocido |
| SWL-978354 | Siete carreras permitidas. El mínimo conservador anterior era cuatro. En la 1.ª, el corredor del sencillo v11 avanzó por passed ball v12 y anotó en el sencillo v13. La lectura histórica de v12 conserva su primera base en la reconstrucción sin passed ball. El jonrón v14 ofrece la trayectoria para que ese mismo corredor anote aun sin el avance. En extras se conserva la distinción entre corredor fantasma, llegada por error y carreras atribuibles a jonrones. | ≥5 CL en Box Score, no total exacto |

La diferencia compatible con la reconstrucción es **15 + ≥5 = ≥20**. El mínimo anterior **≥19** resultaba de sumar 15 y ≥4 sin dar por reconstruida la trayectoria adicional de SWL-978354. El acumulador suma cantidades confirmadas y conserva «≥» si existe incertidumbre. El hallazgo no justifica cambiar las fórmulas o sustituir una cota por una cantidad exacta. Falta repetir la comparación de la APK en Android con los filtros y el mismo Box Score. [Evidencia histórica por partido](SWL-EVIDENCIA-PITCHEO-0019.md)

SWL-095994 y SWL-929159 aparecen como participaciones oficiales del pelotero sin evidencia de que haya lanzado. El perfil conserva la selección por UUID y participación, con el equipo representado comprobado en los datos deportivos.
