# Ranking nacional de jonrones · V5.9

Instalación autorizada y verificada en Supabase LAB. Agrega una RPC autenticada que agrupa jonrones del bateo oficial del año dominicano, con el criterio de publicación del directorio Fanático. Publica los primeros 20, con igual puesto para empates en jonrones. Flutter incluye selector de hits y jonrones detrás de `SWL_RANKING_HR_ENABLED`, desactivado por defecto y habilitado en el flujo de la próxima APK LAB consolidada.

El SQL del commit `498bd8ec580507042c40cbde2e6ce98e2db9825c` pasó el [ensayo aislado](https://github.com/cuevas5406/softball-world-lineup/actions/runs/51317190338) y se instaló como `swl_v59_player_home_run_leaders` en `wgeziptdoabyicufnrfk`. La consulta autenticada devolvió 20 filas válidas, con un máximo de seis HR. Se verificó la ausencia de EXECUTE para anon y service_role. Producción intacta.
