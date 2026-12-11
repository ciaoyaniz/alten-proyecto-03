# PASO 5: Diagnosticar problemas de red

Todo este paso lo hago desde `vm-w11-cli01` hacia `vm-win-dc01`. Primero compruebo que todo funciona con las cuatro herramientas de la consigna y después provoco tres fallos, los diagnostico y los resuelvo.

## Verificar la conectividad

> [!warning] El `ping` a Windows Server necesita su regla
> `vm-win-dc01` solo responde al `ping` porque habilité las reglas **Compartir archivos e impresoras (petición eco: ICMPv4-In)** en el [PASO 1](01-preparar-windows-server.md). Si el `ping` falla con la red bien, lo primero que reviso es que esas dos reglas siguen habilitadas.

Lanzo las cuatro herramientas en PowerShell:

```powershell
ping -n 2 192.168.60.80
# Dos respuestas: hay conectividad IP con el controlador
tracert -d -h 5 192.168.60.80
# Un solo salto: están en la misma red y no pasan por ninguna puerta de enlace
nslookup vm-win-dc01.lab.internal 192.168.60.80
# Tiene que responder 192.168.60.80: el DNS del dominio resuelve el nombre
pathping -n -q 3 -p 100 192.168.60.80
# Enseña la pérdida de paquetes en cada salto. Aquí tiene que ser 0 %
```

`tracert` dice por dónde pasan los paquetes y `pathping` además mide cuántos se pierden en cada salto. `nslookup` pregunta al DNS directamente y por eso distingue un fallo de nombre de uno de red.

![Diagnóstico de conectividad en tres preguntas](../img/diagnostico-red.svg)

> ***Diagrama 04:*** el orden de las preguntas separa los fallos: si el `ping` a la IP falla es la red, si solo falla el nombre es el DNS y si el nombre resuelve pero el puerto no abre es el cortafuegos.

## Casos provocados

### Caso 1 · DNS incorrecto

**Cómo lo provoqué:** en las propiedades de `NAT` y de `LAB` del cliente pongo `192.168.60.1` como servidor DNS. Esa IP es el PC y no tiene ningún servicio de DNS.

**Síntoma:** el `ping` a la IP sigue respondiendo pero el nombre no se resuelve.

```powershell
ping -n 2 vm-win-dc01.lab.internal
# Tiene que fallar porque no encuentra el host
nslookup vm-win-dc01.lab.internal
# Tiene que fallar con un tiempo de espera y el servidor por defecto sale como 192.168.60.1
```

**Diagnóstico:** `ping` a la IP funciona, así que la red está bien. `nslookup` enseña el servidor que preguntó y es el equivocado. Lo confirmo en PowerShell:

```powershell
Get-DnsClientServerAddress -AddressFamily IPv4 | Select-Object InterfaceAlias, ServerAddresses
# Los dos adaptadores salen con 192.168.60.1 en lugar de 192.168.60.80
```

**Causa:** los dos adaptadores apuntan a un DNS que no existe.

**Solución:** vuelvo a poner `192.168.60.80` en los dos adaptadores y repito `nslookup vm-win-dc01.lab.internal` y ya responde.

### Caso 2 · IP duplicada

**Cómo lo provoqué:** en las propiedades de `LAB` del cliente pongo la IP fija `192.168.60.80` con máscara `255.255.255.0`. Es la del controlador y está encendido.

**Síntoma:** Windows avisa de un conflicto de dirección IP y el adaptador se queda sin conexión con la red del curso.

**Diagnóstico:** miro la configuración y los eventos del sistema:

```powershell
ipconfig
# El adaptador LAB sale con una dirección 169.254.x.x o sin conexión por el conflicto
arp -a 192.168.60.80
# Enseña la MAC que contesta por la 192.168.60.80: tiene que ser la del controlador y no la del cliente
Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 4199 } -MaxEvents 1 | Select-Object TimeCreated, Message
# Tiene que salir el conflicto con la MAC de la otra máquina
```

**Causa:** dos equipos reclaman la misma IP y Windows desactiva la dirección del que llegó después.

**Solución:** pongo `LAB` otra vez en **Obtener una dirección IP automáticamente** y el DHCP le da su reserva `192.168.60.220`. Compruebo con `ipconfig`.

### Caso 3 · Firewall bloqueando un puerto

**Cómo lo provoqué:** en la consola de VMware de `vm-win-dc01` creo una regla que bloquea el Escritorio remoto. La hago desde la consola porque una regla de bloqueo podría cortarme el Escritorio remoto.

```powershell
New-NetFirewallRule -DisplayName 'Prueba bloqueo 3389' -Direction Inbound -Protocol TCP -LocalPort 3389 -Action Block
# Una regla de bloqueo gana a las de permitir y corta las conexiones nuevas al 3389
```

**Síntoma:** desde el cliente el `ping` responde pero el puerto no abre.

```powershell
Test-NetConnection vm-win-dc01 -Port 3389
# TcpTestSucceeded tiene que salir False tras esperar: el cortafuegos descarta los paquetes
```

**Diagnóstico:** `ping` funciona y el nombre resuelve, así que no es red ni DNS. Un puerto cerrado sin servicio responde enseguida con un rechazo y uno bloqueado por el cortafuegos se queda esperando. En el servidor listo las reglas de bloqueo:

```powershell
Get-NetFirewallRule -Action Block -Enabled True | Select-Object DisplayName, Direction
# Tiene que salir la regla Prueba bloqueo 3389
```

**Causa:** una regla de entrada bloquea el `3389`.

**Solución:** borro la regla y repito la prueba:

```powershell
Remove-NetFirewallRule -DisplayName 'Prueba bloqueo 3389'
# Desaparece la regla y el puerto vuelve a abrir
```

### Resumen de los casos

| Caso | Síntoma | Herramienta que lo separa | Solución |
|---|---|---|---|
| DNS incorrecto | La IP responde y el nombre no | `nslookup` | DNS `192.168.60.80` en los dos adaptadores |
| IP duplicada | El adaptador pierde la red del curso | `ipconfig`, `arp -a` y el evento 4199 | Volver al DHCP y su reserva |
| Firewall bloqueando un puerto | `ping` responde y el puerto no abre | `Test-NetConnection` | Borrar la regla de bloqueo |

Siguiente: [PASO 6: Comprobar Zabbix](06-comprobar-zabbix.md)
