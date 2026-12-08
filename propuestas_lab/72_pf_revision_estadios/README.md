# PF-08 · Foto privada y revisión de estadios

Depende de las propuestas 69 y 71. Antes de instalar, cotejar el catálogo de LAB y obtener autorización expresa. La captura de foto es opcional. El cliente vuelve a codificar la imagen a PNG sin conservar metadatos del archivo original. El servidor limita tamaño y dimensiones y verifica el encabezado. El archivo queda bajo RLS y sin permisos directos de aplicación. Una cuenta autenticada puede leer la foto aprobada y los revisores habilitados pueden leer fotos pendientes. La UI de partido respeta el mismo criterio de visibilidad del encuentro de la propuesta 71.

El operador de LAB debe aprovisionar revisores explícitamente en la tabla privada mediante una operación autorizada. La instalación no habilita cuentas por defecto. La UI temporal vive en Backoffice de V5.9 y usa RPC que vuelven a validar al revisor. La auditoría de la propuesta 71 registra la cuenta revisora, decisión y fecha. El retiro de aprobación oculta foto y ubicación sin eliminar el archivo. En producción, configurar un flujo para revisar contenido y decodificación antes de publicar cargas de clientes no confiables. La prueba usa PNG sintético, comprueba acceso y conserva información al revertir.

El selector usa teselas OpenStreetMap, atribución visible, identificación de SWL, caché HTTP local y carga solo de la vista actual. GPS y coordenadas manuales siguen disponibles. Quedan pendientes validación física, preflight LAB y autorización específica del SQL.

[Política de teselas](https://operations.osmfoundation.org/policies/tiles/)
