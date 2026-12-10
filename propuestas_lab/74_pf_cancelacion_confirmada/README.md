# PF-20 · Candidata parcial, no autorizable aún

Protege retos ACCEPTED sin partido vinculado mediante solicitud y respuesta del rival, bloqueo de fila, revisión y auditoría privada. Conserva el historial, no elimina registros. Bloquea PREPARE durante una solicitud pendiente y el CANCEL unilateral heredado. Los partidos vinculados mantienen su RPC de cancelación existente.

Pendientes obligatorios: cotejar el contrato real LAB y triggers, integrar Flutter y notificaciones de solicitud/rechazo, ensayo PostgreSQL 17.11 con roles independientes, concurrencia PREPARE/CANCEL, revisión de administradores de ambos equipos (se rechaza su respuesta por precaución), reversión que preserve auditoría, y SHA-256 definitivo. No instalar ni solicitar autorización hasta completar estos controles. No cubre todavía la limpieza administrativa de partidos.

La interfaz Agenda se armoniza con `swl_pf_challenge_cancel`, usando estado y revisión del servidor. No usa la RPC histórica CANCEL para retos aceptados. Si falta el backend, no se ejecuta una cancelación alternativa. Pendiente CI y ensayo integral.

Se añadió un ensayo reproducible de roles, rechazo, revisión, bloqueo de preparación, cancelación heredada, preservación de un partido oficial y reversión. CI pendiente. La reversión conserva tablas y rechaza solicitudes pendientes; retira la protección nueva, por lo que no debe aplicarse sin evaluación del flujo heredado. Falta concurrencia con conexiones independientes y notificaciones.

El complemento avisos-candidata.sql reutiliza v59_notice_emit con clave por reto/revisión/acción y destino del otro equipo; la aceptación utiliza exclusivamente el aviso CANCELLED del trigger existente. Requiere cotejar definición instalada, vigencia de avisos y ensayo con el motor completo. Revertir complemento antes de la candidata principal. No autorizable todavía.

Se invalida la solicitud de la revisión resuelta sin borrar historial. El ensayo incorpora el emisor y trigger archivados de 59 con datos sintéticos; verifica destinatarios, invalidación y aviso final único por cuenta. No prueba todavía el transporte FCM ni la definición instalada en LAB. CI pendiente.

La candidata conjunta del flujo de cancelación es [instalacion-conjunta.sql](instalacion-conjunta.sql), con [reversión conjunta](reversion-conjunta.sql) y [huellas SHA-256](SHA256.txt). El ensayo PostgreSQL 17.11 comprobó que, si falta el emisor de avisos, se revierte la transacción completa, y que con la dependencia presente pasan roles, concurrencia, avisos, preservación y reversión. La eliminación administrativa de partidos sigue fuera de esta transacción y requiere su propio contrato.
