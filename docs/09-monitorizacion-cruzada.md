# PASO 9: Monitorización cruzada

Cada VM vigila a la otra. Zabbix vigila el servidor Windows y un script programado de Windows comprueba cada 5 minutos que Zabbix responde. Después provoco un fallo y genero el informe de alertas.

## Triggers de servicios

Este apartado es en el frontend de Zabbix. Los items de los servicios ya existen del [PASO 7](07-monitorizar-servidor.md). Falta un trigger por servicio para que Zabbix detecte el fallo. En **Data collection > Hosts > vm-win-dc01 > Triggers > Create trigger** creo tres:

| Name | Severity | Expression |
|---|---|---|
| `Servicio DHCP parado en vm-win-dc01` | **High** | `last(/vm-win-dc01/service.info[DHCPServer,state])<>0` |
| `Servicio DNS parado en vm-win-dc01` | **High** | `last(/vm-win-dc01/service.info[DNS,state])<>0` |
| `Servicio AD DS parado en vm-win-dc01` | **High** | `last(/vm-win-dc01/service.info[NTDS,state])<>0` |

El estado `0` es en marcha y cualquier otro valor es un servicio parado o con problemas. La acción del PASO 8 ya envía el correo de estos triggers porque son de severidad **High** y el host está en `Servidores Windows`.

## Script programado

El script [comprobar-zabbix.ps1](../solucion/windows/comprobar-zabbix.ps1) hace `ping` a `vm-ubu-zbx` y abre una conexión al `8080` (el frontend) y al `10051` (el server). Deja una línea con el resultado en un registro y si algo falla deja también un aviso en el registro de Aplicación de Windows.

Primero abro el `10051` en el cortafuegos de `vm-ubu-zbx` solo para el controlador, en la terminal de VS Code de esa VM:

```bash
sudo ufw allow from 192.168.60.80 to any port 10051 proto tcp comment 'Zabbix server desde vm-win-dc01'
# Solo vm-win-dc01 llega al server de Zabbix por el 10051
sudo ufw status | grep 10051
# Tiene que salir la regla con la 192.168.60.80
```

Lo pruebo desde la máquina que lo usa, en PowerShell de `vm-win-dc01`:

```powershell
Test-NetConnection 192.168.60.62 -Port 10051
# TcpTestSucceeded tiene que ser True: el controlador llega al server
```

Copio [comprobar-zabbix.ps1](../solucion/windows/comprobar-zabbix.ps1) a `C:\Lab\scripts\` en `vm-win-dc01`. Lo copio a una carpeta local porque una tarea programada no puede depender de que la carpeta compartida de VMware esté montada.

En **Programador de tareas > Crear tarea...** relleno:

| Pestaña | Valor |
|---|---|
| **General** | nombre `Comprobar Zabbix`, usuario `SYSTEM`, **Ejecutar tanto si el usuario ha iniciado sesión como si no** y **Ejecutar con los privilegios más altos** |
| **Desencadenadores** | **Nuevo** con **Según una programación**, **Una vez**, **Repetir la tarea cada** `5 minutos` **durante** **Indefinidamente** |
| **Acciones** | **Iniciar un programa**: `powershell.exe` con los argumentos `-NoProfile -ExecutionPolicy Bypass -File C:\Lab\scripts\comprobar-zabbix.ps1` |

Lanzo la tarea una vez con el botón derecho > **Ejecutar** y miro el registro:

```powershell
Get-Content C:\Lab\logs\comprobar-zabbix.log -Tail 3
# Tiene que salir una línea con OK y ping, frontend8080 y server10051 en True
```

Para ver que el script detecta un fallo cierro el `10051` a esta VM en `vm-ubu-zbx` y lanzo otra vez la tarea.

> [!warning] Un `deny` de ufw no cierra este puerto
> El `10051` lo publica Docker con el contenedor `zabbix-server`, y Docker escribe sus reglas de iptables por delante de las de ufw. Por eso `sudo ufw insert 1 deny ...` no bloquea nada y la tarea seguiría dando `OK`. Docker revisa antes que sus reglas una cadena propia llamada `DOCKER-USER`, y el bloqueo va ahí.

```bash
sudo iptables -I DOCKER-USER -s 192.168.60.80 -p tcp --dport 10051 -j DROP
# Descarta lo que llega del controlador al 10051 antes de que Docker lo reenvíe al contenedor
```

```powershell
Get-Content C:\Lab\logs\comprobar-zabbix.log -Tail 1
# Tiene que salir FALLO con server10051=False
Get-WinEvent -FilterHashtable @{ LogName = 'Application'; ProviderName = 'LabZabbix'; Id = 900 } -MaxEvents 1 | Select-Object TimeCreated, Id
# Tiene que salir el aviso que dejó el script
```

Quito el bloqueo para dejarlo como estaba:

```bash
sudo iptables -D DOCKER-USER -s 192.168.60.80 -p tcp --dport 10051 -j DROP
# Borra solo la regla de bloqueo; no es persistente, así que un reinicio también la quitaría
```

## Detener un servicio

Provoco el fallo en `vm-win-dc01` parando el servicio DHCP porque no rompe el resto del dominio. En **Herramientas > Servicios** elijo **Servidor DHCP** y pulso **Detener**. También se puede hacer en PowerShell:

```powershell
Stop-Service DHCPServer
# El servicio DHCP queda parado y deja de repartir direcciones
(Get-Service DHCPServer).Status
# Tiene que responder Stopped
```

En menos de un minuto tiene que aparecer en **Monitoring > Problems** el problema `Servicio DHCP parado en vm-win-dc01` como **High** y llegar el correo al supervisor. Lo compruebo también en **Reports > Action log**. Cuando lo he visto arranco el servicio:

```powershell
Start-Service DHCPServer
# El servicio vuelve a funcionar y el problema se cierra solo en Zabbix
```

## Informe de alertas

Este apartado es en `vm-ubu-zbx` y en el frontend. El informe lo genera [informe-alertas.py](../solucion/zabbix/informe-alertas.py), un programa de Python que pide a la API de Zabbix los problemas de los últimos días y escribe una tabla en Markdown. Usa solo la librería estándar de Python y por eso no instalo nada. Lee `ZBX_URL` y `ZBX_API_TOKEN` del [.env](../solucion/.env) y manda el token en la cabecera `Authorization: Bearer`.

Primero creo el token en el frontend con mi usuario de consulta. En **Users > API tokens > Create API token** pongo:

- **Name**: `informe-alertas`.
- **User**: `ciaoyaniz`.
- **Set expiration date and time**: lo dejo marcado con una fecha de caducidad.

Zabbix enseña el token una sola vez y lo copio en ese momento. Copio [.env](../solucion/.env) a `~/alten-proyecto-03/` y lo protejo:

```bash
chmod 600 ~/alten-proyecto-03/.env
# Solo mi usuario puede leerlo porque va a llevar el token de la API
code ~/alten-proyecto-03/.env
# Abre el archivo para escribir el token detrás de ZBX_API_TOKEN=
```

El [.env](../solucion/.env) lleva la URL del frontend, el usuario, el token y los días que cubre el informe. Escribo el token en el editor sin comillas ni espacios y nunca en un comando porque la terminal guarda historial.

> [!warning] El token da acceso a la API
> El usuario `ciaoyaniz` solo tiene permiso de lectura sobre `Servidores Windows`, y por eso el informe solo muestra esos hosts. Aun así no copio el token a ningún otro archivo ni lo pego en capturas.

Copio [informe-alertas.py](../solucion/zabbix/informe-alertas.py) a `~/alten-proyecto-03/zabbix/` y lo ejecuto desde la raíz:

```bash
python3 zabbix/informe-alertas.py
# Escribe la tabla de alertas en pantalla y en informe/alertas-FECHA.md
```

La tabla tiene una fila por problema con su inicio, el host, el nombre de la alerta, la severidad y cuándo se resolvió. Tiene que salir el servicio DHCP parado, la CPU y el disco de los PASO 8 y 9. El informe exportado de mi laboratorio lo aporto yo, porque depende de las alertas que genere cada ejecución.

Siguiente: [PASO 10: Comprobar el proyecto](10-comprobar-proyecto.md)
