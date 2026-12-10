# PF-13 · Créditos al jardinero corto

Requiere el contrato privado de créditos de la propuesta 54. Añade SF a las posiciones que pueden recibir créditos y admite diez defensores distintos. El servidor conserva la comprobación de posición vigente y los límites de outs de la jugada. Es independiente del crédito automático al receptor de 67.

El ensayo en PostgreSQL 17.11 usa el motor archivado, acredita a SF en un doble play con cambio de mitad, oculta ese crédito al deshacer, comprueba que el registro original sobrevive y anota un hit con out. La reversión restaura la validación anterior para escrituras futuras y conserva los créditos ya registrados. Cotejar el contrato instalado y obtener autorización con las [huellas SHA-256](SHA256.txt).
