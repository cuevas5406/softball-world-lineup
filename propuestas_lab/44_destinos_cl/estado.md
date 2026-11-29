# Destinos alternativos en un batazo posterior

En el Box Score del mánager, «Revisar destino en un batazo posterior» lista
batazos con bases alternativas verificables. Se ordenan por versión dentro
de la media entrada. El editor carga a los corredores del estado alternativo,
incluidos los que ya anotaron en el juego real. Permite registrar destino,
orden de retiros y cruces, y distinguir fuerza de jugada de tiempo. La
revisión es separada de la anotación en vivo y no añade consultas allí.

El cálculo compartido reproduce todos los corredores del estado alternativo.
Conserva los resultados certificados y usa el cálculo previo como respaldo
cuando el recorrido no puede reconstruirse. El pitcher responsable sigue
siendo el que deriva el historial oficial, no el mánager que revisa ni el
pitcher presente en el batazo posterior. Se crean recorridos independientes
por stint cuando se conoce que el relevista entró con bases vacías. La
reconstrucción de su estado completo cuando entra con corredores heredados
aún usa el cálculo conservador previo. Falta registrar o reconstruir de
forma completa las posiciones reales cuando la bitácora no contiene todos
los avances, de modo que ese estado alternativo pueda sembrarse con la
ocupación oficial exacta.

## Inventario y control

- A la estructura de Fase 2.3 se agregan una tabla privada con RLS, una
  función privada para dependencias y una RPC de revisión. El nuevo permiso
  de ejecución se reserva a authenticated y la función verifica rol, equipo,
  versión de partido y revisión esperada bajo el bloqueo del partido.
- La revisión inserta una fila con juego, media entrada, evento y versión,
  actor, destinos, orden y dependencias. No reescribe jugadas ni marcador.
  La responsabilidad del pitcher se resuelve sin persistir una segunda
  atribución editable.
- La RPC de lectura común devuelve destinos solo si sus dependencias siguen
  vigentes. Si cambia un evento anterior, se anula o se reemplaza su
  evidencia, devuelve el número de revisión pero omite los destinos efectivos
  para que Flutter pueda volver a pedirlos y la siguiente edición evite
  sobrescrituras.
- El lote conserva comprobaciones de los tres partidos protegidos y
  termina con ROLLBACK. Es un borrador y no habilita el flujo en LAB.

## Pruebas

prueba_aislada.mjs recibe el SQL como argumento y usa Node.js con
@electric-sql/pglite. Ejecuta el borrador con esquema mínimo y comprueba un
ciclo de revisión, proyección, rechazo de versión obsoleta, destinos
duplicados, invalidación por anulación, rechazo del usuario ajeno y rollback.
El permiso de roster se simula: faltan pruebas con las RPC de LAB, una base
equivalente, contención real de dos sesiones y comparación de los eventos y
snapshots protegidos además de las tres filas de referencia.
