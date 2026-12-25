# Provincia y municipio en el registro de equipos · V5.9

Candidato SQL sin ejecutar. Agrega un campo separado para municipio y un catálogo de pares válidos. Un valor de municipio exige una provincia válida y un par presente en el catálogo. El campo es opcional para los equipos anteriores a esta propuesta y el ranking continúa usando provincia. La reversión se detiene si ya se guardó algún municipio.

La semilla candidata contiene 158 entradas en las 31 provincias y el Distrito Nacional. Parte del [catálogo histórico de dominio público](https://github.com/raydelto/provincias_dominicanas) con Baitoa, Matanzas y San Víctor incorporados. Está pendiente el cotejo integral de vigencia y nombres con la [división territorial de la ONE](https://www.one.gob.do/media/zsrmjfzp/divisi%C3%B3n-territorial-2021.pdf).

La inspección de solo lectura de LAB confirmó la firma `swl_create_team(text,text) → uuid` y su validación de correo confirmado. La nueva RPC valida el par territorial y delega la creación a la función existente. Luego guarda el municipio en la misma transacción, limitado al equipo que acabó de crear el usuario. Se conservan la asignación de administrador inicial y la auditoría. Antes de habilitar en Flutter, falta verificar íntegramente el catálogo y ensayar permisos, escritura atómica y reversión.
