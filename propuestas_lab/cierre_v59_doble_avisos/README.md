# Candidato: aviso específico de doble jornada
No instalado. No ejecutado. Debe verificarse en PostgreSQL aislado antes de LAB.
El disparador existente solo cambia el horario si aún es futuro; el candidato
emite un aviso independiente cuando se habilita el segundo partido. Reutiliza
la infraestructura existente y conserva auditoría. Casos a verificar: cierre
antes/después de la hora prevista, firma sin duplicado, aceptación tardía,
cancelación, reapertura y nuevo cierre, concurrencia, destinatarios y push.
