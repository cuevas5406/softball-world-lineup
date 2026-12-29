# Doble jornada V5.9 — candidata, NO instalada

- Los dos retos para un rival registrado se crean en una sola transacción mediante las RPC existentes, con el mismo estadio, intervalo inicial de tres horas, identidad de pareja y solicitud idempotente.
- La ficha de Agenda identifica cada partido. El segundo conserva su propia aceptación, preparación y anotación; no se cambia el motor deportivo.
- Al finalizar el primero por `Knockout` o `Súper knockout`, se adelanta el segundo aceptado y todavía pendiente; la ruta existente de cambio de horario genera avisos y elimina recordatorios obsoletos. Si todavía no fue aceptado, se revisa el cierre al aceptarlo.
- El segundo no puede empezar antes de que termine el primero. No se adelanta un encuentro cancelado o en curso. Los externos sin identidad registrada mantienen el flujo anterior: su vínculo bilateral necesita un diseño específico.
- Flutter gate `SWL_DOUBLE_AGENDA_ENABLED` apagado por defecto y excluido de la próxima APK hasta superar instalación aislada y LAB autorizadas.
- La reversión se niega a perder identidades de jornadas existentes.

## Aceptación requerida antes de activar

1. Cotejar firmas y definiciones instaladas de retos, estadios, notificaciones, finalización y guardas de inicio. Verificar que los motivos persistidos de KO/SKO coinciden exactamente.
2. PostgreSQL 17.11 aislado: instalar/revertir; permisos de anónimo/usuario ajeno/mánager; local y visitante; fallo del segundo sin persistir primero ni avisos; reintento idéntico, conflictivo y concurrente; fechas atravesando medianoche; estadio válido/inválido; preservar los datos previos.
3. Probar aceptación simultánea con cierre KO/SKO, partido normal, segundo no aceptado/cancelado/en vivo, bloqueo si primer partido aún activo, notificación de cambio a usuarios pertinentes y deduplicación. Probar colisiones con otros retos y ausencia de deadlock con PREPARE; una excepción en un trigger no debe impedir una jugada legítima.
4. Cotejar Deshacer después de FINAL y corrección/reapertura de la primera pizarra: confirmar política de horario adelantado si el cierre se revierte y bloqueo si el segundo ya inició. No habilitar mientras no se compruebe. Aclarar cómo proceder cuando se cancela el primer partido y cómo se aceptan ambos encuentros con una sola acción si se exige.
5. Instalación LAB separada, pruebas físicas de ambos mánagers y fanático; solo entonces activar gate.

No se ejecutó SQL, no se cambió LAB o producción y no se compiló APK. Este archivo describe una candidata técnica, no una implementación certificada.

## Revisión 2 — cotejo LAB de solo lectura, 29/12
Las firmas y columnas necesarias existen en PostgreSQL 17.11, la protección de cancelación está activa y el trigger real de notificaciones observa UPDATE de retos y genera CHANGE al variar el horario. `pf103_undo` y `v57_undo_dp` pueden restaurar IN_PROGRESS desde FINAL no firmado: se incorporó recuperación del horario automático anterior al Deshacer antes de arrancar el segundo, respetando cambios manuales. Para evitar dos juegos activos de la misma jornada, la candidata rechaza la reapertura del primero si el segundo ya está en IN_PROGRESS/FINAL/OFFICIAL; decisión de seguridad que debe aprobar el arquitecto antes de instalar. Se serializa inicio/reapertura por identidad de pareja. [Ensayo r2](https://github.com/cuevas5406/softball-world-lineup/actions/runs/52447725582) aprobado con PostgreSQL aislado y trigger espía de horario. No equivale a entrega real de notificaciones ni integración completa de juego. La instalación LAB y la activación del gate siguen pendientes de autorización específica de la revisión 2.
