# Propuesta 93 · flujo editorial de anuncios y carrusel

Destino previsto: Supabase LAB `wgeziptdoabyicufnrfk`. Depende de la autorización MFA de la propuesta 75, el gestor de campañas instalado y las políticas existentes del bucket `swl-sponsor-banners`. La instalación agrega una tabla privada con RLS y dos RPC. No toca datos, secuencias ni políticas existentes de Storage.

El borrador y la publicación vigente se almacenan por separado. Publicar exige autorización MFA y la revisión vigente del borrador. Para campañas existentes también se comprueba la revisión de la campaña al actualizarla. La RPC pública del carrusel proyecta únicamente las columnas explícitas de publicaciones activas, vigentes y ordenadas. Las fechas se operan en hora dominicana. La interfaz exige cargar y revisar la imagen antes de publicar y exige repetir esa revisión al cambiar los campos. La imagen elegida se previsualiza localmente; al guardar se sube al bucket público existente. Eso no incorpora el borrador al catálogo de la APK, aunque el archivo subido resulta visible para quien conozca su URL.

La reversión retira las dos RPC y conserva la tabla, registros y archivos. Las campañas ya publicadas mediante el gestor previo conservan su última versión. Antes de solicitar instalación, ensayar en aislamiento creación de borradores, publicación, caducidad, orden, conflicto concurrente de revisiones, permisos AAL1/AAL2 y reversión. No se ejecutó la propuesta.

| Archivo | SHA-256 |
| --- | --- |
| instalacion.sql | b9662de5e9d6f15730080e313380c8d6cba6e061b41947ef514ee0bfc8df1fbe |
| reversion.sql | 15012320105c728aab9b745ea23c8e7b231eb66c7cc65e303b94061115c5b17e |
