# PASO 3: Configurar DHCP y DNS

En este paso configuro DHCP y DNS en `vm-win-dc01`. La consigna no tiene ninguna tarea que cree el cliente y lo necesito para la reserva (lleva su MAC) y para probar la GPO del PASO 2, así que lo creo aquí cuando el DHCP ya reparte.

## DHCP

Este apartado es en `vm-win-dc01`. En **Administrador del servidor > Administrar > Agregar roles y características** instalo el rol **Servidor DHCP**. Al terminar pulso el enlace **Completar la configuración de DHCP** de la bandera de notificaciones. El asistente crea los grupos de seguridad de DHCP y **autoriza** el servidor en Active Directory con la cuenta `LAB\ciaoyaniz`. Sin esa autorización un DHCP de dominio no reparte y en la consola aparece con una flecha roja.

Hay un detalle que importa en este servidor y es que tiene dos adaptadores. El DHCP no debe escuchar en `NAT`, porque ahí ya reparte VMnet8. En **Administrador de DHCP** abro con el botón derecho `vm-win-dc01.lab.internal` > **IPv4 > Propiedades > Opciones avanzadas > Enlaces** dejo marcado solo el adaptador `LAB`.

Creo el ámbito con **IPv4 > Nuevo ámbito...**:

| Pantalla | Valor |
|---|---|
| **Nombre** | `LAB` |
| **Intervalo de direcciones IP** | inicial `192.168.60.100`, final `192.168.60.229`, longitud `24` |
| **Agregar exclusiones** | `192.168.60.100` a `192.168.60.109` |
| **Duración de la concesión** | la de por defecto |
| **Configurar las opciones DHCP ahora** | **Sí** |
| **Enrutador (puerta de enlace predeterminada)** | vacío |
| **Nombre de dominio y servidores DNS** | dominio `lab.internal` y servidor `192.168.60.80` |
| **Servidores WINS** | vacío |
| **Activar ámbito** | **Sí** |

El ámbito llega hasta la `.229` y la `.220` queda dentro para la reserva. La exclusión de la `.100` a la `.109` deja hueco para futuras IP fijas y las IP fijas de los proyectos (de la `.60` a la `.67` y la `.80`) quedan fuera del reparto. No reparto puerta de enlace porque VMnet1 no tiene salida, y sí reparto el DNS para que el cliente encuentre el dominio.

## Crear la VM del cliente

Este apartado es en el PC. Creo `vm-w11-cli01` como en el PASO 1 con **Archivo > Nueva máquina virtual > Típica** y **Instalaré el sistema operativo más tarde**:

| Campo | Valor |
|---|---|
| **Sistema operativo invitado** | Microsoft Windows > Windows 11 x64 |
| **Nombre de la máquina virtual** | `vm-w11-cli01` |
| **Tamaño máximo del disco** | `80` GB |
| **Memoria** | `4096` MB |
| **Procesadores** | `2` |
| **Adaptadores de red** | el primero en **NAT** y el segundo en **Sólo host** |
| **CD/DVD** | la ISO de Windows 11 Pro de `E:\Sistemas Operativos` |

> [!warning] Windows 11 cifra la VM y pide 2 núcleos
> Windows 11 necesita TPM y VMware lo añade al elegirlo como sistema invitado, y para eso cifra la VM con una contraseña que pide en el asistente. La guardo porque sin ella la VM no arranca. Además Windows 11 pide dos núcleos como mínimo y la consigna da 1 vCPU, así que pongo 2 procesadores para que el instalador acepte el equipo.

Antes de encenderla leo la MAC del segundo adaptador en **VM > Configuración > Adaptador de red** (el segundo) **> Avanzado...** en **Dirección MAC**. La necesito para la reserva.

## Reserva para el cliente

Este apartado es en `vm-win-dc01`. En **Administrador de DHCP** abro el ámbito y con el botón derecho en **Reservas** elijo **Nueva reserva...**:

| Campo | Valor |
|---|---|
| **Nombre de reserva** | `vm-w11-cli01` |
| **Dirección IP** | `192.168.60.220` |
| **Dirección MAC** | la MAC del segundo adaptador, sin separadores |
| **Descripción** | `Cliente del dominio` |
| **Tipos de reserva admitidos** | **Ambos** |

## Zonas y registros DNS

> [!info] Cómo está montado el DNS del dominio
> Al promocionar el servidor, `lab.internal` se creó como una zona **integrada en Active Directory**. Sus datos se guardan en el propio directorio y se replican con él, y los equipos del dominio registran solos sus registros A y los del controlador (los SRV). Lo que no existe es la zona inversa y los registros de las máquinas de los proyectos 1 y 2 porque no son del dominio, así que los añado a mano.

En **Administrador de DNS > vm-win-dc01** hago cuatro cosas:

1. Con el botón derecho en el servidor > **Propiedades > Interfaces** elijo **Solo las siguientes direcciones IP** y dejo `192.168.60.80`, para que no conteste por el NAT.
2. Con el botón derecho en **Zonas de búsqueda inversa > Nueva zona...** creo una zona principal integrada en Active Directory para todos los servidores DNS del dominio, de IPv4 con el id de red `192.168.60` y con actualizaciones dinámicas seguras.
3. Con el botón derecho en **lab.internal > Nuevo host (A o AAAA)** creo los tres registros A con **Crear registro de puntero (PTR) asociado** marcado.
4. Con el botón derecho en **lab.internal > Nuevo alias (CNAME)** creo los tres alias.

| Tipo | Nombre | Destino |
|---|---|---|
| A | `vm-ubu-app` | `192.168.60.60` |
| A | `vm-ubu-pgsql` | `192.168.60.61` |
| A | `vm-ubu-zbx` | `192.168.60.62` |
| CNAME | `app` | `vm-ubu-app.lab.internal` |
| CNAME | `db` | `vm-ubu-pgsql.lab.internal` |
| CNAME | `zabbix` | `vm-ubu-zbx.lab.internal` |

El registro PTR de `vm-win-dc01` (la `.80`) lo creo a mano en la zona inversa con **Nuevo puntero (PTR)** porque el registro A del controlador ya existía. Compruebo en PowerShell:

```powershell
nslookup vm-ubu-zbx.lab.internal 192.168.60.80
# Tiene que responder 192.168.60.62
nslookup zabbix.lab.internal 192.168.60.80
# Tiene que responder con el alias vm-ubu-zbx.lab.internal y su dirección
nslookup 192.168.60.60 192.168.60.80
# La consulta inversa tiene que responder vm-ubu-app.lab.internal
```

## Instalar el cliente

Este apartado es en `vm-w11-cli01`. Arranco la VM e instalo Windows 11 en español con el disco entero y en el instalador elijo la edición **Windows 11 Pro**, porque la Home no se une a un dominio. En el asistente de la primera configuración creo la cuenta local `ciaoyaniz` con su contraseña tecleada. En la versión 26H2 la cuenta local no sale directa si hay red y el asistente pide iniciar sesión con una cuenta Microsoft. Para saltármelo tengo dos caminos y con cualquiera de los dos acabo en la pantalla de crear una cuenta local:

- Cuando el asistente pide la cuenta Microsoft pulso `Mayús + F10` para abrir una consola, escribo `start ms-cxh:localonly` y se abre directamente el formulario de la cuenta local. En la VM de VMware este atajo puede necesitar `Fn` o hacer clic dentro de la ventana antes.
- Si el atajo no responde apago la VM y desmarco **Conectado** en el **Adaptador de red** del NAT (**VM > Configuración > Adaptador de red**). Sin Internet el asistente ofrece continuar con una configuración limitada y deja crear la cuenta local. Cuando acabo el asistente vuelvo a marcar **Conectado**.

Con la cuenta local el equipo todavía no está en el dominio. Eso lo hago más adelante, cuando ya tiene la IP del DHCP.

> [!warning] Edición Home
> La instalación sencilla de VMware se salta la pantalla de la edición y deja Windows 11 Home. Lo compruebo en **Configuración > Sistema > Acerca de** y si en **Edición** no pone **Pro** no podré unirlo al dominio. De Home a Pro no se sube sin comprar una licencia, así que reinstalo en la misma VM para conservar su MAC y que la reserva DHCP siga valiendo. Apago la VM y en **VM > Configuración > CD/DVD** monto la ISO de `E:\Sistemas Operativos`. Arranco con **VM > Energía > Encender en el firmware**, pongo el CD/DVD el primero en **Boot** y guardo. En el instalador pulso **No tengo clave de producto**, elijo **Windows 11 Pro** y borro las particiones del disco antes de instalar.

Instalo VMware Tools y la carpeta compartida igual que en el [PASO 1](01-preparar-windows-server.md) y compruebo la IP en PowerShell:

```powershell
ipconfig /all
# El segundo adaptador tiene que tener 192.168.60.220 y el servidor DHCP 192.168.60.80
```

Con la reserva y el DHCP autorizado el adaptador de VMnet1 recoge la `.220` y el DNS del dominio por DHCP. En **Configuración > Red e Internet > Configuración de red avanzada** renombro los adaptadores a `NAT` y `LAB` como en el servidor.

![DHCP y localización del controlador de dominio](../img/dhcp-union.svg)

> ***Diagrama 02:*** el cliente recibe de `vm-win-dc01` la IP reservada y el DNS del dominio. Con ese DNS pregunta por los registros SRV y encuentra al controlador para unirse.

## Unir el cliente al dominio

Este apartado es en `vm-w11-cli01`. Los comandos los lanzo en una ventana de PowerShell abierta como administrador (botón derecho en **PowerShell > Ejecutar como administrador**) porque cambiar el DNS y la métrica de un adaptador pide permisos elevados, y la cuenta `ciaoyaniz` aunque sea administradora trabaja sin ellos. El adaptador `NAT` lleva el DNS de VMnet8 y ese no sabe nada de `lab.internal`. Windows consulta por el adaptador de mejor métrica y casi siempre elegiría el del NAT, así que el registro SRV del controlador no saldría y la unión fallaría. Por eso pongo el DNS `192.168.60.80` en los dos adaptadores y bajo la métrica de `LAB` a 10 y subo la de `NAT` a 50. El DC resuelve Internet por sí mismo con sus servidores raíz y así el cliente no depende del DNS de VMnet8:

```powershell
Set-DnsClientServerAddress -InterfaceAlias NAT, LAB -ServerAddresses 192.168.60.80
# Los dos adaptadores preguntan al DNS del dominio
Set-NetIPInterface -InterfaceAlias LAB -InterfaceMetric 10
# LAB es el adaptador preferido
Set-NetIPInterface -InterfaceAlias NAT -InterfaceMetric 50
# NAT queda solo para salir a Internet
nslookup lab.internal
# Tiene que responder la 192.168.60.80 como servidor y como dirección
```

En **Configuración > Sistema > Acerca de > Cambiar el nombre de este equipo (opciones avanzadas) > Cambiar...** pongo el nombre `vm-w11-cli01` y en **Miembro del dominio** `lab.internal`. Me pide credenciales y uso `LAB\ciaoyaniz` tecleada en su ventana. Cuando termina reinicio.

Compruebo en PowerShell del servidor que el equipo cayó en la OU y que tiene su concesión:

```powershell
Get-ADComputer vm-w11-cli01 | Select-Object DistinguishedName
# Tiene que salir dentro de OU=Equipos,DC=lab,DC=internal
Get-DhcpServerv4Lease -ScopeId 192.168.60.0 | Select-Object IPAddress, ClientId
# Tiene que salir la 192.168.60.220 con la MAC del cliente
```

## Probar la GPO

Este apartado es en `vm-w11-cli01`. Inicio sesión como `LAB\sara.lopez` con la contraseña inicial y el sistema me obliga a cambiarla. Veo el fondo `lab.internal`, el Panel de control no abre y los **Documentos** apuntan al servidor. Lo confirmo en PowerShell:

```powershell
gpresult /r /scope user
# En la lista de GPO aplicadas tiene que salir GPO-Usuarios-Escritorio
reg query "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders" /v Personal
# Tiene que apuntar a \\vm-win-dc01\Redirigidas$\sara.lopez\Documentos
```

Siguiente: [PASO 4: Compartir y proteger carpetas](04-compartir-proteger-carpetas.md)
