# PASO 8: Crear alertas

Creo los dos triggers del servidor Windows, una acción que envía el correo a un supervisor y las provoco para ver que funcionan.

## Crear los triggers

En **Data collection > Hosts > vm-win-dc01 > Triggers > Create trigger** creo los dos con las macros del host del [PASO 7](07-monitorizar-servidor.md), para poder cambiar el umbral sin tocar la expresión:

| Campo | Trigger de CPU | Trigger de disco |
|---|---|---|
| **Name** | `CPU de vm-win-dc01 por encima del 85 %` | `Espacio libre en C: de vm-win-dc01 por debajo del 10 %` |
| **Severity** | **High** | **High** |
| **Expression** | `avg(/vm-win-dc01/perf_counter_en["\Processor(_Total)\% Processor Time"],3m)>{$LAB.CPU.MAX}` | `last(/vm-win-dc01/vfs.fs.size[C:,pfree])<{$LAB.DISCO.LIBRE.MIN}` |

El trigger de CPU usa la media de tres minutos para que un pico corto no avise. El de disco usa el último valor porque el espacio libre cambia despacio. La clave de cada expresión es la del item que creé en el PASO 7: si apuntara a una clave que no existe el trigger se guardaría pero nunca saltaría.

## Supervisor y acción

El correo va a un usuario de Zabbix con un medio de tipo correo. En **Users > User groups > Create user group** creo `Supervisores` con el permiso **Read** sobre `Servidores Windows`. Un usuario solo recibe avisos de los hosts que puede ver. Después, en **Users > Users > Create user**:

| Campo | Valor |
|---|---|
| **Username** | `supervisor` |
| **Groups** | `Supervisores` |
| **Password** | la tecleo en su campo |
| **Role** | `User role` |

En la pestaña **Media** pulso **Add** con el tipo **Email** del proyecto 2 (el que usa Gmail), **Send to** `mi_correo@gmail.com` como marcador que sustituyo por mi correo y todas las severidades marcadas.

La acción se crea en **Alerts > Actions > Trigger actions > Create action**:

- **Name**: `Aviso al supervisor por correo`.
- **Conditions**: `Host group` *equals* `Servidores Windows` y `Trigger severity` *is greater than or equals* `Average`.
- **Operations**: **Add** > **Send message** con el usuario `supervisor` y **Send only to** `Email`.
- **Recovery operations**: **Add** > **Notify all involved**, para que llegue también el aviso de que se resolvió.

Dejo el mensaje por defecto del tipo de medio porque ya trae las macros del evento con su sustitución. Una acción sin condición de host mandaría correo de cualquier máquina y por eso la limito al grupo.

## Provocar la alerta de CPU

Este apartado es en `vm-win-dc01`. Copio [generar-carga.ps1](../solucion/windows/generar-carga.ps1) a `C:\Lab\scripts\` y lo lanzo para llevar la CPU al 100 % durante 6 minutos. Con la media de 3 minutos le da tiempo a saltar:

```powershell
powershell -ExecutionPolicy Bypass -File C:\Lab\scripts\generar-carga.ps1 -Minutos 6
# Un trabajo por CPU al 100 % hasta que pase el tiempo. Acaba con "Carga terminada"
```

En **Monitoring > Problems** tiene que aparecer el problema de CPU como **High** a los 3 o 4 minutos. Cuando acaba la carga el problema se cierra solo y llega el aviso de resuelto.

## Provocar la alerta de disco

Llenar un disco de 50 GB hasta quedar por debajo del 10 % libre costaría muchos GB de escritura. En vez de eso subo el umbral del host. En **Data collection > Hosts > vm-win-dc01 > Macros** cambio `{$LAB.DISCO.LIBRE.MIN}` de `10` a `99`. Como el disco tiene menos del 99 % libre, el trigger salta en la siguiente lectura. Después devuelvo la macro a `10` y el problema se resuelve.

## Documentar las alertas

Compruebo que cada alerta salió de Zabbix y llegó en **Reports > Action log**: tiene que salir la acción `Aviso al supervisor por correo` con el usuario `supervisor` y el estado de enviado. Después miro el buzón de `mi_correo@gmail.com`: el asunto sigue el formato del medio y empieza por `Problem:` para el aviso y `Resolved` para la recuperación, con el nombre del trigger.

| Alerta | Cómo la provoqué | Dónde la vi |
|---|---|---|
| CPU por encima del 85 % | [generar-carga.ps1](../solucion/windows/generar-carga.ps1) durante 6 minutos | **Monitoring > Problems**, **Reports > Action log** y el correo |
| Espacio libre por debajo del 10 % | Macro `{$LAB.DISCO.LIBRE.MIN}` a `99` | **Monitoring > Problems**, **Reports > Action log** y el correo |

Si el problema aparece en **Monitoring > Problems** pero no llega el correo, el fallo está en la acción o en el medio y no en el trigger. En ese caso reviso primero el estado del envío en **Reports > Action log**.

Siguiente: [PASO 9: Monitorización cruzada](09-monitorizacion-cruzada.md)
