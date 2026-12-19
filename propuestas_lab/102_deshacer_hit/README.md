# Candidata 102 · Deshacer el último hit (SWL V5.9)

**No autorizada ni ejecutada.** Rama pruebas-de-V5.9, base c824e528c53cd25368bfe8e86b8397024bdf455f. El código Flutter solo ofrece el botón con `hit_undo_available: true` en el evento vigente; el servidor anterior no emite la marca. Se conserva RPC de OUT/DP sin cambios. La migración propuesta agrega una RPC independiente y captura antes de la anotación bajo el bloqueo existente.

## Alcance inicial

Sencillo, doble, triple y jonrón sin retiro adicional y sin cambio de media entrada ni cierre/decisión pendiente. No se prometen reversiones de hits históricos (sin respaldo), hits con retiro de corredor, cierre por ventaja/knockout, firmas, cancelaciones o versiones posteriores. Las rutas previamente autorizadas de tercer out y doble play no se sustituyen. Mantener respaldo privado para auditoría; la reversión de la migración retira únicamente la marca de capacidad de los eventos respaldados y conserva datos deportivos y anulaciones.

## Verificación obligatoria antes de solicitar instalación

- Cotejar el cuerpo real de `swl_v56_apply_hit`, sus llamadas, ACL, trigger de identidad, publicación Realtime, funciones oficiales de bateo/Box Score, historial y acumulados vigentes. El parche exige anclas únicas y metadatos invariantes; no es evidencia de compatibilidad del motor instalado.
- Ejecutar exclusivamente en PostgreSQL 17 aislado con los cuerpos archivados/confirmados. Probar 1B/2B/3B/HR; bases vacías/ocupadas/llenas; 0/1/2 outs; conteo previo parcial; orden 9–13 con vuelta al primero; carreras y RBI por entrada; identidad del corredor y corredor fantasma; crédito H de pitcheo; excluir reversión de las proyecciones oficiales sin borrar original.
- Rechazar ausencia de respaldo, ID/version desactualizados, dos solicitudes paralelas, repetición, actor distinto, permisos revocados, firma, cierre, cancelación y decisiones pendientes. No marcar hits no elegibles. Comprobar que el golpe no elegible sigue anotándose normalmente.
- Probar rollback de la instalación y la reversión tras anotación (sin perder partidos), permisos sin sesión/anon, captura privada y restauración de la función sin cambiar owner, ACL ni search_path. No certificar con solo pruebas estáticas.
- Después de aprobación explícita y ensayo aislado verificado, solicitar autorización independiente antes de aplicar en LAB. No generar APK intermedia, no iniciar V6.0.
