# Registro de CL para partidos nuevos

## Flujo propuesto

1. El mánager registra el error como hoy. El servidor conserva quién estaba
   en cada base, el bateador, la versión, el pitcher y las decisiones
   reales de avance, anotación, retiro y orden relevante del tercer out.
   El botón de registrar conserva su ruta rápida. La evaluación de CL no
   impide otra jugada.
2. Cuando no hay corredores afectados, cuando el anotador ya proporcionó la
   reconstrucción, o cuando la clasificación se deduce con certeza, no se
   pregunta nada. Correr por error no vuelve sucia automáticamente una carrera
   de un corredor que llegó por hit.
3. Cuando hay un avance cuya causa cambiaría la clasificación, el diálogo de
   error ofrece un control plegado y opcional. Después del cierre de la media
   entrada, las carreras que sigan indeterminadas se revisan a demanda desde
   el Box Score. Aquí se pueden tomar en cuenta las jugadas posteriores.
   «No se puede determinar» conserva el guion en la estadística.

## Propuesta visual

> **Error defensivo**  
> Se mantienen el bateador, corredores y destinos actuales.  
> **▸ Sin el error · opcional**  
> Bateador: habría sido retirado / habría llegado / no se puede determinar.  
> Por corredor afectado: permanece / avanza a base / anota / out / no se puede determinar.  
> Si hay varios outs o cruces, mostrar el orden únicamente si puede cambiar la carrera.  
> **Cancelar** · **Registrar error**

El control aparece plegado solo si la jugada afecta otros corredores y
la causa del avance o del retiro no se deduce. La tarjeta de revisión del
Box Score pregunta solo por diferencias que afectan una carrera real.
No ofrecer al mánager campos de C, CL, ERA, WHIP ni BF para editarlos.

## Reconstrucción

Reproducir dos estados, real y sin errores, por media entrada. Sembrar la
reconstrucción del relevista al entrar con los outs y las bases oficiales.
En el estado colectivo conservar la secuencia teórica de toda la mitad.
Conservar el pitcher responsable por UUID aunque entre un relevo o corredor
emergente. Un out de un corredor llegado por error no debe duplicar un out
teórico ya cargado. Un retiro simultáneo solo se traslada al estado
reconstruido cuando habría ocurrido sin el error. El tercer out teórico
cierra ese estado. El orden de anotación y retiros decide las jugadas de
tiempo. Un avance que todavía pueda variar no basta para certificar una CL.

La bola pasada del receptor es un avance excluido en el estado reconstruido.
El lanzamiento descontrolado y la base robada se conservan cuando están
identificados. Un corredor que avanzó con bola pasada podría anotar igualmente
por una jugada posterior. «Motivo desconocido» conserva la incertidumbre;
no se equipara a un lanzamiento descontrolado. Usar el motivo ya disponible en
el selector y no añadir una segunda pregunta a la jugada normal.

## Contrato del servidor pendiente

- Guardar los hechos alternativos por versión de evento y jugador, con motivo,
  orden, versión de esquema y registro de revisiones. Deben distinguir un
  resultado desconocido de una reconstrucción completa sin retiros.
- La RPC de anotación guarda su información opcional en la transacción de la
  jugada. La RPC de revisión de una mitad verifica partido, rol, versión,
  existencia de los corredores, destinos y consistencia con el orden. No
  acepta totales de CL aportados por un cliente. En caso de duda guarda el
  estado incompleto. La anulación excluye la jugada y las evaluaciones que
  dependan de ella. Las revisiones se conservan, con su actor, para auditoría.
- El servidor cruza las evidencias con el historial efectivo y publica solo
  una proyección estadística, sin actor ni notas. Tanto la consulta del mánager
  como la lista de campos del fanático deben incluir la misma proyección.
  No debe sobrescribir ni reetiquetar eventos históricos.
- Flutter ya acepta el siguiente contrato como un campo de lectura
  en un evento que anotó una carrera. Comprueba la identidad del corredor
  y el titular del crédito antes de usarlo. Los valores admitidos son
  EARNED, UNEARNED y UNKNOWN. Si falta una proyección compatible,
  permanece el cálculo histórico. El lector no incorpora un editor ni
  una escritura sobre Supabase.

```json
{
  "cl_reconstruction": {
    "schema": 1,
    "runs": {
      "<uuid del anotador>": {
        "pitcher_id": "<uuid del pitcher responsable>",
        "pitcher": "UNEARNED",
        "team": "UNEARNED"
      }
    }
  }
}
```

La proyección anterior depende de una revisión efectiva de toda la mitad.
C y el contador oficial no cambian por una revisión de CL. La propuesta
SQL es una base de almacenamiento privado, todavía falta implementar
las RPC de validación y la proyección antes de probar una instalación.
