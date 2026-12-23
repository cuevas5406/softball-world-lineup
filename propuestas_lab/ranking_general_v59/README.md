# Ranking general de peloteros · SWL V5.9

Primer corte del ranking para Inicio de Mánager, Pelotero y Fanático. La sección carga al abrirse, muestra hasta 20 líderes en hits y muestra sus jonrones como dato complementario. Los empates en hits comparten puesto. El período es el año calendario en Santo Domingo según la fecha del partido oficial.

La RPC usa el cálculo de bateo oficial de la base y aplica el mismo criterio de publicación que el directorio Fanático. Devuelve el nombre deportivo y los totales del ranking. Una cuenta autenticada puede consultarlo sin importar su rol deportivo. No depende de Torneos y Copas.

El ensayo aislado en PostgreSQL 17.11 verificó empates, límite de año, exclusión de partidos no oficiales y fichas ocultas o no autorizadas, Deshacer y permisos. La reversión eliminó la RPC y restauró el esquema con las 44 jugadas sintéticas conservadas. La validación de Flutter aprobó 496 pruebas y 92 contratos Python. La instalación autorizada en LAB aplicó el SQL del commit `abd0e42538907f0eae4dd066f8ee048520550aef`, SHA-256 `c6f408a77b1e6aea5a63b5712f792842bc1a108b9fceb0fe37ecb40b1be0571b`. Se verificaron la huella del cuerpo instalado, los permisos y la consulta bajo rol `authenticated` en una transacción de solo lectura. La RPC devolvió 20 filas válidas y se conservaron los nueve partidos oficiales del año. Queda pendiente el recorrido Android en los tres roles. Producción quedó intacta.

- [Ensayo SQL aislado](https://github.com/cuevas5406/softball-world-lineup/actions/runs/51151725224)
- [Validación Flutter](https://github.com/cuevas5406/softball-world-lineup/actions/runs/51151110135)
