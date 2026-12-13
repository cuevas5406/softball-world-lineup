# 97 · Publicidad geográfica y auditoría nominal

Candidata exclusiva para LAB. Requiere el catálogo de campañas de V5.9, 75, 91, 93 y 96. No incorpora campañas, imágenes ni operaciones de auditoría nuevas. Conserva los permisos de las RPC modificadas y sus metadatos. Las campañas vigentes sin reglas siguen siendo nacionales. Se mantienen los borradores, calendarios y publicaciones independientes.

Una zona puede ser provincia, municipio, sector o radio. Varias zonas se combinan por unión. Los nombres se cotejan con la geocodificación de Android y se comparan sin diferencias por mayúsculas, espacios o acentos comunes. Cuando faltan país dominicano, zona o precisión suficiente, el cliente muestra únicamente contenido nacional o las zonas que sí puede verificar. Para un radio se exige que la precisión reportada quepa en la cobertura. El dispositivo no envía ubicación a Supabase. La ubicación se toma bajo demanda, se mantiene en memoria hasta cinco minutos y se puede descartar desde Inicio. Android puede usar su proveedor de geocodificación para resolver los nombres.

Las RPC antiguas quedan restringidas a publicaciones nacionales. La nueva proyección entrega únicamente campañas vigentes y sus reglas, mediante las cuales Flutter decide qué mostrar. La bitácora propia añade nombres actuales cuando la referencia sigue disponible y conserva los identificadores.

Antes de instalar en LAB, verificar contratos, huellas de datos, secuencias, Storage y ACL. Confirmar preservación antes del COMMIT y desde otra sesión. Para la reversión, la transacción aborta mientras exista un borrador o publicación con cobertura local. Esto evita que un anuncio localizado se vuelva nacional tras retirar el filtro. El ensayo usa PostgreSQL 17.11 desechable en loopback con los archivos archivados de las dependencias.

Alex Mono y CrediGo quedan bajo administración del Backoffice. El código anterior solo contiene tarjetas escritas en Flutter, sin imágenes originales incluidas para esas dos marcas. La instalación conserva los registros que existan y se debe comprobar su disponibilidad en LAB antes de la validación. Si falta una creatividad, se necesita el archivo original para cargarla. No se implantan imágenes de sustitución.

[Huellas SHA-256](SHA256.txt) · [Ensayo](ensayo.py)
