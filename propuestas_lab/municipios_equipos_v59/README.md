# Provincia y municipio en el registro de equipos · V5.9

Candidato SQL sin ejecutar. Agrega un campo separado para municipio y un catálogo de pares válidos. Un valor de municipio exige una provincia válida y un par presente en el catálogo. El campo es opcional para los equipos anteriores a esta propuesta y el ranking continúa usando provincia. La reversión se detiene si ya se guardó algún municipio.

La semilla candidata contiene 158 entradas en las 31 provincias y el Distrito Nacional. Parte del [catálogo histórico de dominio público](https://github.com/raydelto/provincias_dominicanas) con Baitoa, Matanzas y San Víctor incorporados. Está pendiente el cotejo integral de vigencia y nombres con la [división territorial de la ONE](https://www.one.gob.do/media/zsrmjfzp/divisi%C3%B3n-territorial-2021.pdf).

Antes de habilitar el registro, verificar la firma y las autorizaciones de `swl_create_team` y preparar una ruta que guarde la provincia y el municipio juntos sin eludir sus controles. Después, conectar el desplegable dependiente en Flutter y comprobar que el cambio de provincia borra el municipio anterior.
