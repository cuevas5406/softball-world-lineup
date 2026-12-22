# PF106-L — Plan privado de carreras limpias retenidas

Candidato **NO EJECUTADO**. PostgreSQL 17.11 aislado loopback únicamente tras autorización específica. No Supabase LAB ni producción.

- Nuevo planificador privado STABLE, sin SECURITY DEFINER ni EXECUTE a roles app. No modifica funciones anteriores ni datos. Depende de A revisión 2, B–K revisión 2; huellas de A/J/K verificadas.
- Apelación ordinaria no forzada, CL activa, último compuesto FC/doble/triple sin hit/error, sin reclasificación SF. Reconstruye media entrada cerrada desde eventos consecutivos, hits con avance explícito y outs simples sin avance, valida tres outs y lanzador único mediante bitácora de pitcheo, contrasta identidad de bases con snapshot PF103 y carreras/entradas con marcador. Exige cero errores defensivos del equipo en todo el partido (límite conservador), no evidencia ambigua, sustituciones, corredores fantasma, PB, relevos ni eventos faltantes. Rechaza repetición de anotador UUID en un mismo ledger y otros casos sin evidencia.
- El plan identifica carreras retenidas (incluidas las anteriores al último batazo) con dueño y estado EARNED, versión de anotación y plan PF106-A. **apply_allowed=false**. Mantiene gates J y K; no autoriza escritura, no publica proyección CL ni altera cálculo actual. Se requiere propuesta posterior de integración atómica y de proyección/Deshacer antes de habilitar app.
- Arnés: regresiones K/J/I/H/F/B/PF105, reconstrucción real de hits mediante RPC archivada y final compuesto, OUT simple sintético registrado, prueba con carrera retenida en fly y con jonrón anterior, rechazos por actor/error/cambio pitcher/factores ambiguos/identidad de bases y gate público J intacto; plan repetible sin escritura, catálogo y snapshot, ACL y reversión exacta. No ejecución realizada.
- Huellas SHA-256:
  - instalacion.sql: `063fda489cd3d4eb486d29e39738ad2e4d4283bb277ba1e281cd3b2ccaa3ce18`
  - reversion.sql: `0878c4d2d57d1a8a0ca54f334f55af758a2a578c4906f81e9124d938addb4268`
  - ensayo.py: `1c05adc095290991267870093c094d50ea6c22e7dba2e9f7198f9aaf30845c91`
