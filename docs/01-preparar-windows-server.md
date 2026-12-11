# PASO 1: Preparar Windows Server

Este es el primer paso del proyecto y empieza con la VM del controlador de dominio. No hay ninguna VM Linux nueva porque `vm-ubu-zbx` ya existe del proyecto 2, así que hasta el PASO 6 solo trabajo con Windows.

## Crear la VM

Este apartado es en el PC. La red ya está preparada de los proyectos anteriores y uso la VMnet1 en `192.168.60.0/24` sin DHCP y la VMnet8 en NAT tal como las dejé.

En **Archivo > Nueva máquina virtual > Típica** elijo **Instalaré el sistema operativo más tarde** porque así VMware no usa la instalación fácil y veo las pantallas del instalador. Después pongo el sistema invitado y los datos de la VM:

| Campo | Valor |
|---|---|
| **Sistema operativo invitado** | Microsoft Windows > Windows Server 2022 |
| **Nombre de la máquina virtual** | `vm-win-dc01` |
| **Tamaño máximo del disco** | `50` GB |
| **Memoria** | `4096` MB |
| **Procesadores** | `1` |
| **Adaptador de red** (el primero) | **NAT** |
| **Agregar > Adaptador de red** (el segundo) | **Sólo host** |
| **CD/DVD > Usar archivo de imagen ISO** | la ISO de Windows Server 2022 de `E:\Sistemas Operativos` |

El orden de los adaptadores importa y no lo cambio: el primero es el NAT para salir a Internet y el segundo es la red del curso. Los dos tienen que estar en **Conectado**.

## Instalar Windows Server

Enciendo la VM y sigo el instalador en español. Elijo **Windows Server 2022 Standard Evaluation (Experiencia de escritorio)**, la instalación personalizada y el disco de 50 GB entero. El instalador pide la contraseña de `Administrador` y la tecleo en su ventana, sin apuntarla en ningún archivo.

Cuando arranca el escritorio compruebo la versión en PowerShell:

```powershell
[System.Environment]::OSVersion.Version
# Tiene que salir una versión 10.0.20348, que es Windows Server 2022
```

## VMware Tools y carpeta compartida

Sin VMware Tools no hay carpetas compartidas y tampoco ratón integrado, así que los instalo antes de configurar nada. Los archivos de `solucion/` que necesitan las VM Windows los copio desde esa carpeta compartida a `C:\Lab`.

1. En VMware ejecuto **VM > Instalar VMware Tools**.
2. En la VM abro la unidad de CD y ejecuto `setup64.exe` con la instalación **Típica**. Al terminar reinicio.
3. Con la VM apagada abro **VM > Configuración > Opciones > Carpetas compartidas** y marco **Siempre habilitado**.
4. Marco **Asignar como unidad de red en invitados Windows** y con **Agregar...** añado la carpeta `solucion/` de este proyecto con el nombre `solucion`.

Compruebo la carpeta en PowerShell de la VM:

```powershell
Get-PSDrive -PSProvider FileSystem
# Tiene que aparecer la unidad de red de las carpetas compartidas
Test-Path "\\vmware-host\Shared Folders\solucion"
# Tiene que responder True: la VM ve la carpeta del PC
```

## Configuración básica

Todo este apartado es en `vm-win-dc01` y se hace por la interfaz.

### Adaptadores e IP fija

En **Administrador del servidor > Servidor local** pulso el enlace de **Ethernet0** para abrir **Conexiones de red**. Cambio el nombre de cada adaptador desde su menú contextual **Cambiar nombre**:

| Adaptador de VMware | Nombre en Windows |
|---|---|
| Adaptador 1 (NAT) | `NAT` |
| Adaptador 2 (Sólo host) | `LAB` |

Después abro **Propiedades > Protocolo de Internet versión 4 (TCP/IPv4)** de `LAB` y pongo:

| Campo | Valor |
|---|---|
| **Usar la siguiente dirección IP** | marcado |
| **Dirección IP** | `192.168.60.80` |
| **Máscara de subred** | `255.255.255.0` |
| **Puerta de enlace predeterminada** | vacía |
| **Servidor DNS preferido** | `192.168.60.80` |

La IP la fijo yo porque VMnet1 no tiene DHCP y el servidor no puede cambiar de dirección. No pongo puerta de enlace porque esa red no tiene salida y la salida a Internet es la del adaptador `NAT`. El DNS apunta a la propia máquina porque en el PASO 2 se convierte en el DNS del dominio.

### Nombre y zona horaria

En **Servidor local > Nombre de equipo** pulso **Cambiar...** y escribo `vm-win-dc01`. Reinicio cuando lo pide. En **Servidor local > Zona horaria** elijo **(UTC+01:00) Bruselas, Copenhague, Madrid, París** para que los eventos y las alertas de Zabbix salgan con la hora de Madrid.

### Escritorio remoto y cortafuegos

En **Servidor local > Escritorio remoto** pulso **Deshabilitado** y en la ventana marco **Permitir las conexiones remotas a este equipo** con la casilla de autenticación a nivel de red marcada. El cortafuegos de Windows se queda activo en los tres perfiles y esa acción abre sola su regla de Escritorio remoto.

> [!warning] El `ping` a Windows Server no responde por defecto
> Windows Server bloquea el eco ICMPv4 de entrada aunque la red esté bien. Antes de hacer `ping` a `192.168.60.80` habilito en la VM las reglas de entrada **Compartir archivos e impresoras (petición eco: ICMPv4-In)**. Hay una para los perfiles Dominio y Privado y otra para el Público y activo las dos.

La regla está en **Windows Defender Firewall con seguridad avanzada > Reglas de entrada**. En cada una pulso **Habilitar regla** desde el panel de acciones.

### Comprobación

En PowerShell de la VM compruebo lo configurado:

```powershell
Get-NetIPAddress -InterfaceAlias LAB -AddressFamily IPv4 | Select-Object IPAddress, PrefixLength
# Tiene que salir 192.168.60.80 con el prefijo 24
(Get-TimeZone).Id
# Tiene que responder Romance Standard Time: la hora de Madrid
(Get-ItemProperty 'HKLM:\System\CurrentControlSet\Control\Terminal Server').fDenyTSConnections
# Tiene que responder 0: el Escritorio remoto está permitido
```

Desde el PC compruebo que llego a la VM y a su puerto de Escritorio remoto:

```powershell
Test-NetConnection 192.168.60.80 -Port 3389
# TcpTestSucceeded tiene que ser True: el PC llega al Escritorio remoto
ping 192.168.60.80
# Tiene que responder: las reglas ICMPv4 están habilitadas
```

Con eso ya puedo entrar por **Conexión a Escritorio remoto** del PC a `192.168.60.80` y trabajar más cómodo que en la consola de VMware.

## Snapshot inicial

Apago la VM desde **Inicio > Apagar** y con ella apagada ejecuto **VM > Instantánea > Tomar instantánea**. La llamo `base-instalada` y en la descripción pongo que es el servidor con la IP, el nombre, la hora, el Escritorio remoto y el cortafuegos.

> [!warning] Instantáneas siempre con la VM apagada
> Una instantánea en caliente puede tardar horas o colgar la VM, así que la hago siempre con la VM apagada. Si una prueba posterior sale mal vuelvo a esta con **VM > Instantánea > Administrador de instantáneas**.

Siguiente: [PASO 2: Crear el dominio](02-crear-dominio.md)
