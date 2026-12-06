# PF-11 · Publicación al registrar y fichar

Instalar después de PF-01 (60_pf_registro) y PF-11 (63_pf_visibilidad), con autorización expresa. Añade la RPC autenticada `swl_pf_register_public_player`, que reutiliza el control de mánager, el recibo idempotente y la autorización privada. Sin cambios en filas deportivas durante la instalación. Las escrituras de alta y publicación solo ocurren al usar la RPC. El retiro previo se respeta al reintentar. Revertir esta capa antes de las dependencias. La reversión conserva registros, decisiones y auditoría.

El ensayo de Peloteros en PostgreSQL 17.11 verifica el rechazo sin mayoría de edad confirmada, el alta con autorización, la ausencia de cuenta vinculada, el reintento sin duplicación y el retiro. La proyección completa con una cuenta Fanático en LAB requiere autorización aparte. Para fichas sintéticas, consultar el procedimiento de 63_pf_visibilidad.
