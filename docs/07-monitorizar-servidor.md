# PASO 7: Monitorizar el servidor

Instalo el agente de Zabbix en el controlador de dominio, lo doy de alta en Zabbix y creo los items que pide la consigna: CPU, RAM, disco, servicios de Windows y latencia.

> [!info] Cómo hablan el server y el agente
> El **server** de Zabbix guarda los datos y el **agente** corre en la máquina vigilada y lee sus valores. En un check **pasivo** el server abre la conexión al puerto `10050` del agente y le pide un item y por eso el cortafuegos de Windows tiene que dejar entrar al server. El agente solo responde a las IP que lleva en `Server=`. Una conexión desde un contenedor sale por el NAT de Docker con la IP de `vm-ubu-zbx`, así que esa es la IP que el agente tiene que aceptar. Los checks simples como el `ping` no usan el agente porque los hace el propio server.

## Instalar el agente

Este apartado es en `vm-win-dc01`. Descargo yo el instalador MSI de **Zabbix Agent 2** de la rama 7.4 desde la página de descargas de Zabbix y lo dejo en `C:\Lab\`. Es el `zabbix_agent2-7.4.16-windows-amd64-openssl.msi` de la versión de la consigna y no está en `solucion/` porque es un instalador externo.

Ejecuto el MSI y relleno el asistente:

| Pantalla | Valor |
|---|---|
| **Host name** | `vm-win-dc01` |
| **Zabbix server IP/DNS** | `192.168.60.62` |
| **Agent listening port** | `10050` |
| **Server or Proxy for active checks** | vacío, porque uso solo checks pasivos |
| **Add the agent location to the PATH** | marcado |

El **Host name** tiene que ser idéntico al nombre del host en el frontend. Compruebo la versión instalada en PowerShell:

```powershell
& 'C:\Program Files\Zabbix Agent 2\zabbix_agent2.exe' -V
# Tiene que enseñar Zabbix Agent 2 con una versión 7.4.x
(Get-Service 'Zabbix Agent 2').Status
# Tiene que responder Running
```

## Abrir el puerto 10050

En **Windows Defender Firewall con seguridad avanzada > Reglas de entrada > Nueva regla...** creo una regla con estos valores:

| Pantalla | Valor |
|---|---|
| **Tipo de regla** | **Puerto** |
| **Protocolo y puertos** | **TCP** y puerto local `10050` |
| **Acción** | **Permitir la conexión** |
| **Perfil** | **Dominio**, **Privado** y **Público** marcados |
| **Nombre** | `Zabbix Agent 2 desde vm-ubu-zbx` |

Marco los tres perfiles porque tras promocionar el servidor el adaptador `LAB` pasa al perfil **Dominio** y una regla solo para **Privado** no se aplicaría. Después abro las propiedades de la regla > **Ámbitos > Dirección IP remota > Estas direcciones IP > Agregar** y pongo `192.168.60.62`.

El MSI deja además su propia regla **Zabbix Agent 2 listen port** con el `10050` abierto a cualquier IP. La deshabilito con **Deshabilitar regla** en el panel de acciones, porque con ella abierta la mía no limita nada. Así el puerto solo está abierto al server de Zabbix:

```powershell
Get-NetFirewallRule -DisplayName 'Zabbix Agent 2*' | Select-Object DisplayName, Enabled
# Solo tiene que salir habilitada Zabbix Agent 2 desde vm-ubu-zbx
```

Compruebo el puerto desde la máquina que lo usa, en la terminal de VS Code de `vm-ubu-zbx`:

```bash
nc -zv 192.168.60.80 10050
# Tiene que decir que la conexión se ha realizado: el 10050 está abierto para esta VM
```

## Dar de alta el host

Entro como `Admin` y en **Data collection > Hosts > Create host** relleno:

| Campo | Valor |
|---|---|
| **Host name** | `vm-win-dc01` |
| **Templates** | `Windows by Zabbix agent` |
| **Host groups** | `Servidores Windows` |
| **Interfaces** | **Add > Agent**, **IP address** `192.168.60.80`, **Connect to** **IP** y **Port** `10050` |

En la pestaña **Macros > Inherited and host macros** añado dos macros del host que uso en el PASO 8: `{$LAB.CPU.MAX}` con valor `85` y `{$LAB.DISCO.LIBRE.MIN}` con valor `10`. Tras un par de minutos, en **Data collection > Hosts** el icono **ZBX** de `vm-win-dc01` tiene que estar en verde.

> [!tip] Si tengo que rehacer el host
> [importar-vm-win-dc01.yaml](../solucion/zabbix/importar-vm-win-dc01.yaml) es el host ya terminado, con sus macros, los items de abajo y los triggers del PASO 8. Si reinstalo Zabbix, lo cargo en **Data collection > Hosts > Import** en lugar de rellenar los formularios otra vez.

## Verificar la conectividad

Desde `vm-ubu-zbx` compruebo la red y el puerto con los mismos comandos que usa el server:

```bash
ping -c 3 192.168.60.80
# Tiene que responder: la regla de eco ICMPv4 del PASO 1 sigue habilitada
nc -zv 192.168.60.80 10050
# Tiene que conectar: el agente es alcanzable
```

Para que Zabbix mida también la latencia hacia el cliente, habilito en `vm-w11-cli01` el eco ICMPv4. Windows 11 también lo bloquea por defecto:

```powershell
Get-NetFirewallRule -Name 'FPS-ICMP4-ERQ-In*' | Enable-NetFirewallRule
# Habilita las reglas de eco de entrada y el cliente responde al ping
```

## Crear los items

Creo los items del host en **Data collection > Hosts > vm-win-dc01 > Items > Create item**. Las tres primeras claves van con valores de porcentaje y los servicios con el estado numérico:

| Name | Type | Key | Type of information | Units | Update interval |
|---|---|---|---|---|---|
| `CPU: uso total` | Zabbix agent | `perf_counter_en["\Processor(_Total)\% Processor Time"]` | Numeric (float) | `%` | `30s` |
| `RAM: disponible` | Zabbix agent | `vm.memory.size[pavailable]` | Numeric (float) | `%` | `1m` |
| `Disco C: libre` | Zabbix agent | `vfs.fs.size[C:,pfree]` | Numeric (float) | `%` | `1m` |
| `Servicio DHCP` | Zabbix agent | `service.info[DHCPServer,state]` | Numeric (unsigned) | | `30s` |
| `Servicio DNS` | Zabbix agent | `service.info[DNS,state]` | Numeric (unsigned) | | `30s` |
| `Servicio AD DS` | Zabbix agent | `service.info[NTDS,state]` | Numeric (unsigned) | | `30s` |
| `Latencia hacia vm-win-dc01` | Simple check | `icmppingsec[192.168.60.80]` | Numeric (float) | `s` | `1m` |
| `Latencia hacia vm-w11-cli01` | Simple check | `icmppingsec[192.168.60.220]` | Numeric (float) | `s` | `1m` |

Uso `perf_counter_en` y no `perf_counter` porque el primero lleva los nombres de los contadores en inglés y funciona aunque Windows esté en español. En el estado de un servicio el valor `0` es en marcha. Las dos latencias son checks simples: los hace el server y por eso llevan la IP de la máquina y no `localhost`.

La clave de un servicio lleva el nombre corto y no el que sale en la consola de servicios. Lo saco con `Get-Service` en `vm-win-dc01`:

```powershell
Get-Service DHCPServer, DNS, NTDS | Select-Object Name, DisplayName
# Name es el nombre corto que usa Zabbix y DisplayName es el que sale en la consola
```

Compruebo cada item en **Monitoring > Latest data** filtrando por el host. Los tres servicios tienen que valer `0` y la CPU, la RAM y el disco tienen que dar un porcentaje, y las dos latencias un valor en segundos. Hasta que no hay datos de un item no creo su trigger.

## Vigilar el cliente

La consigna solo pide vigilar el servidor, pero añado también `vm-w11-cli01` para que todas las máquinas del laboratorio estén en Zabbix. Dejo el mismo MSI de la 7.4.16 en la carpeta `windows` de la carpeta compartida y en el cliente lanzo [instalar-agente-cliente.ps1](../solucion/windows/instalar-agente-cliente.ps1). El script comprueba que el MSI lo ha firmado Zabbix y lo instala. También deja el `10050` abierto solo a `192.168.60.62` y habilita el eco ICMPv4:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "\\vmware-host\Shared Folders\solucion\windows\instalar-agente-cliente.ps1"
# Abre una ventana de administrador que tiene que acabar con "INSTALACION TERMINADA"
```

En el PC y desde la carpeta `proyectos` lanzo [alta-cliente.ps1](../solucion/zabbix/alta-cliente.ps1). Crea el grupo `Clientes Windows` y el host `vm-w11-cli01` con la plantilla `Windows by Zabbix agent` y la IP `192.168.60.220` de su reserva DHCP:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\alten-proyecto-03\solucion\zabbix\alta-cliente.ps1
# Pide el usuario y la contraseña de Zabbix y tiene que acabar con ALTA TERMINADA
```

En **Monitoring > Hosts** el icono **ZBX** de `vm-w11-cli01` tiene que acabar en verde. Cuando apago el cliente sale el problema de agente no disponible y se cierra solo al encenderlo.

## El dashboard del proyecto

Con los items ya llegando, creo el dashboard del proyecto con el script de los dashboards del proyecto 2. Desde la carpeta `proyectos` lo lanzo con `-Actualizar` para que meta también el cliente:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\alten-proyecto-02\solucion\scripts\crear-dashboards.ps1 -Actualizar
# Pide el usuario y la contraseña de Zabbix y tiene que salir CREADO o ACTUALIZADO en LAB P3 · Dominio Windows
```

En **Dashboards > LAB P3 · Dominio Windows** tienen que salir arriba el agente y los servicios AD DS, DNS y DHCP en verde, el ping al cliente y el tiempo encendido. Debajo salen la CPU, la memoria y el disco `C:` en indicadores, la latencia y los servicios en gráficos. Al final salen el agente, la carga y el disco de `vm-w11-cli01`. Las tarjetas de los servicios usan `0` como en marcha, igual que el item.

Siguiente: [PASO 8: Crear alertas](08-crear-alertas.md)
