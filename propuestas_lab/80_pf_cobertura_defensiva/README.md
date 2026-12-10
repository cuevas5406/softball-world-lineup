# PF-15 · Evidencia de cobertura por partido y equipo

Candidata para LAB después de 67, 76 y 79 y del motor privado 54. La captura marca una jugada nueva solo cuando el anotador confirma los créditos, todos sus PO coinciden con los outs efectivos y un error tiene responsable. El ponche ordinario de 67 puede confirmar su PO automático. La marca se guarda en el crédito privado del evento, con la misma transacción, versión y validación de alineación.

La proyección privada añade el número de créditos revisados y los outs oficiales esperados de la defensa. El cliente exige que vea todos los registros de cada jugada relevante, que no existan créditos sin revisar, y que la suma de PO y errores concilie con el partido oficial. Deshacer usa la exclusión preexistente por versión. Los históricos, las capturas parciales y las proyecciones con créditos ocultos permanecen indeterminados.

El ensayo usa el motor archivado y la cadena 67, 76 y 79 en PostgreSQL 17.11 desechable. Verifica marca, proyección y reversión conservando créditos privados. La reversión retira primero la proyección y restaura las funciones previas. Aplicarla antes de revertir 67, 76 o 79. [Huellas SHA-256](SHA256.txt).
