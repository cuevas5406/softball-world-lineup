# PF106-D — Reclasificación de fly de sacrificio por cuarto out (candidata)
No ejecutar sin autorización específica. No se habilita en el cliente ni se otorga EXECUTE a roles de aplicación.

En WBSC 2026–2029, reglas 1.2.5 y 1.2.6 (SP/FP), una apelación adicional puede anular carreras. El criterio de SF de anotación oficial exige que anote un corredor por un fly atrapado (o por ciertas circunstancias expresamente calificadas por el anotador). Referencias: [WBSC FP](https://static.wbsc.org/uploads/federations/8/cms/documents/e044bf0e-5318-23e3-9d48-32fda7d42482.pdf), [WBSC SP](https://static.wbsc.org/uploads/federations/8/cms/documents/e765975d-2cf3-163e-22aa-87b143905ba0.pdf).

Alcance estricto: una jugada original COMPOUND_OUT, SF=1/AB=0, atrapada y tercer out ya registrado, apelación no forzada válida del corredor que anula todas las carreras y CE; CL desactivada, original anotador y ventana/versionado confirmados. Requiere confirmación separada de reclasificar SF a AB y de que las demás clasificaciones y créditos defensivos son correctos. Devuelve AB=1, SF=0, CA/CE=0 para el evento; conserva PA, outs, hits, turno y pitcheo. Reutiliza reconstrucción y proyecciones PF106-B, y su Deshacer. Evento original no se modifica; marcador append-only con overlay. No suma un cuarto out a IP. No cubre apelación forzada, hit a elección defensiva, cambio de PO/A/E, CL activa, finales ni múltiples apelaciones. El cliente actual rechaza este nuevo overlay, por lo que se mantiene exclusivamente privado hasta adaptar y ensayar Flutter.

Instalación: `cb4467771cbaa504e3f8c114c1625a9ff0344e07b5919b8d0cd7fe65df9b754f`
Reversión: `3dd86a1f5716488f096dfad19b96e53698132b58f09b4c70f82fd9bbeef16f01`
Arnés: `3ad036e66c412d83212b0993132b6f06cc083de8f469749add2b9702a3c408cd`

Arnés ejecutable tras autorización: regresión PF106-B, cuentas sintéticas y PostgreSQL 17.11 loopback; ACL, rechazos, snapshot, proyecciones del evento y acumulados, carreras/CE/AB/SF/PA, créditos, pitcheo, turno, Deshacer y reversión exacta; guardia contra retirar la propuesta cuando exista histórico incluso deshecho. No prueba PostgREST ni dispositivos.
