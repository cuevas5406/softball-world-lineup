# PF-06 · Piloto integral alojado en GitHub Actions

La conectividad administrativa de solo lectura con TLS verificado ya fue aprobada en el run 49447243911. Este paquete preserva ese resultado y propone la adaptación del ejecutor que activa temporalmente el rol. Reutiliza el DSN administrativo y el host configurados en PF06-LAB, puerto de sesión 5432 y la CA oficial fijada. El usuario de la conexión dedicada ante el pooler es `swl_pf99_edge.wgeziptdoabyicufnrfk`; se comprueba el usuario efectivo PostgreSQL `swl_pf99_edge`. Se mantiene el worker Edge del commit `f5d1639c4eaeee81ea6b44dcce97b86aa1d08ed9`.

## Insumos pendientes

- **Custodia.** Usar un custodio externo existente si dispone de bucket privado y clave RSA KMS con RSAES_OAEP_SHA_256. Reutilizar esos recursos a través de OIDC y limitar sus permisos al entorno GitHub `PF06-LAB`, una sola clave y el prefijo `swl/pf06-lab/`. No conceder borrado de respaldos. Configurar la variable `SWL_PF06_KMS_CUSTODY` con `region`, `role_arn`, `key_arn` y `bucket`. El coordinador almacena solo el sobre cifrado, lo relee y demuestra la recuperación antes de tocar LOGIN. La clave RSA privada permanece con KMS. Si no existe una custodia compatible, detenerse antes de aprovisionar. Queda excluida el alta de servicios o de infraestructura por este paquete.
- **Datos sintéticos.** Crear en Auth LAB exclusivamente `pf06-synth-manager-v59@example.invalid` y `pf06-synth-observer-v59@example.invalid`, confirmados, con contraseñas volátiles custodiadas. Usar el Dashboard o un operador de Auth ya autorizado, sin persistir una clave privilegiada en Actions. Aplicar [fixture.sql](fixture.sql) solo bajo la autorización de abajo. Es una transacción de inserciones acotada a dos equipos, un pelotero, una fila de roster y un mánager para el primer equipo. Se detiene si encuentra un fixture previo o roles para esas cuentas. La secuencia normal de equipos avanzará al crear los dos equipos sintéticos. Guardar el manifiesto ya previsto `SWL_PF06_SYNTHETIC_FIXTURE` con las dos cuentas y los UUID fijados en el SQL. Ninguno de los secretos de conectividad ya configurados se reemplaza.

## Autorización única para ejecución

> Autorizo exclusivamente en Supabase LAB `wgeziptdoabyicufnrfk` el alta de esas dos cuentas sintéticas y el archivo `fixture.sql` con SHA-256 indicado en `SHA256.txt`. Autorizo activar solo el modo manual `hosted-pilot` en `pruebas-de-V5.9`, agregando su opción al registro inerte de `main`, mediante los dos YAML exactos del paquete. Autorizo el ejecutor adaptado al Session pooler, preservando `verify-full`, la provisión temporal del rol dedicado y ambos secretos Edge, la custodia y recuperación mediante recursos externos ya existentes y el despliegue exclusivo del commit Edge fijado.
>
> El piloto se limita a los datos sintéticos del fixture, conserva su auditoría y el respaldo cifrado, y debe revocar consentimientos de prueba, retirar secretos, anular la contraseña y comprobar NOLOGIN desde otra sesión al cierre. Se mantiene el alcance previamente aceptado del riesgo SCRAM y la ventana máxima de 24 horas. Esta autorización no cubre contratación de servicios, cuentas reales, producción, contraseñas principales ni APK.

Los YAML con sufijo `candidate` están guardados como propuestas. Las únicas rutas de activación futuras son `.github/workflows/pf06-lab.yml` en `pruebas-de-V5.9` y en `main`, respectivamente. El registro en `main` continúa con un job inerte y sin permisos. Ningún workflow de firma se incluye.

## Validación del paquete

Pruebas locales con dobles comprobaron host, proyecto y puerto de sesión, CA fijada, TLS de cliente, identidad efectiva y construcción de la URL del rol dedicado con el sufijo LAB. Se verificó la sintaxis de ambos YAML. Quedan pendientes la ejecución del fixture, el proveedor externo real, la prueba del rol dedicado y el ensayo completo. El preflight administrativo histórico no se repitió en LAB.

PF-20 sigue independiente. La autorización anterior continúa vigente, pero el ensayo real requiere el cliente LAB con un mánager de pruebas y las sesiones AAL2 reales de A y B. No se utilizan los seis retos existentes ni se establecen designaciones mientras falten esas sesiones.
