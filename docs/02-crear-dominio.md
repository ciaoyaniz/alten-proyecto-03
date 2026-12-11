# PASO 2: Crear el dominio

Todo este paso lo hago en `vm-win-dc01`. Entro por Escritorio remoto con `Administrador` y empiezo por entender cómo se organiza lo que voy a montar.

> [!info] Cómo se organiza un dominio de Active Directory
> **Active Directory Domain Services (AD DS)** es la base de datos de un dominio y vive en los controladores de dominio. Guarda usuarios, grupos, equipos y las políticas que se les aplican. Los objetos se ordenan en **unidades organizativas (OU)** y una GPO solo se puede enlazar a un dominio o a una OU. El DNS es parte del dominio porque los equipos encuentran al controlador con registros SRV dentro de la zona `lab.internal`. Por eso el rol de DNS se instala a la vez que se promociona el servidor y la IP de `vm-win-dc01` tiene que ser fija y estar escrita como DNS en su propio adaptador.

## Instalar el rol AD DS

En **Administrador del servidor > Administrar > Agregar roles y características** elijo la instalación basada en características, el servidor local y el rol **Servicios de dominio de Active Directory**. Acepto las características que añade y termino con **Instalar** sin reiniciar.

## Promocionar el servidor

Cuando termina, en la bandera de notificaciones del Administrador del servidor pulso **Promover este servidor a controlador de dominio** y relleno el asistente:

| Pantalla | Valor |
|---|---|
| **Configuración de implementación** | **Agregar un nuevo bosque** con el nombre de dominio raíz `lab.internal` |
| **Opciones del controlador de dominio** | nivel funcional por defecto, **Servidor de Sistema de nombres de dominio (DNS)** y **Catálogo global (GC)** marcados |
| **Contraseña de modo de restauración de servicios de directorio** | la tecleo en su ventana y la guardo fuera de los archivos |
| **Opciones de DNS** | aviso de que no se puede crear la delegación: lo dejo pasar |
| **Opciones adicionales** | nombre NetBIOS `LAB` |
| **Rutas de acceso** | las que propone |

El aviso de la delegación DNS sale porque `lab.internal` no existe en ningún DNS superior y es normal en un dominio de laboratorio. El servidor se reinicia solo y a partir de ahí entro como `LAB\Administrador`.

En **Conexiones de red** abro las propiedades de `NAT`, luego **Propiedades > TCP/IPv4 > Opciones avanzadas > DNS** y desmarco **Registrar las direcciones de esta conexión en DNS**. Así el controlador no publica en el DNS la IP del NAT porque no sirve a nadie de la red del curso.

Compruebo el dominio en PowerShell:

```powershell
Get-ADDomain | Select-Object DNSRoot, NetBIOSName
# Tiene que salir lab.internal y LAB
Get-Service NTDS, DNS, Netlogon | Select-Object Name, Status
# Los tres tienen que estar en Running
nslookup lab.internal 192.168.60.80
# Tiene que responder con la 192.168.60.80: el DNS del dominio contesta
```

## Unidades organizativas

En **Herramientas > Usuarios y equipos de Active Directory** creo cuatro OU debajo de `lab.internal` con **Nuevo > Unidad organizativa**: `Usuarios`, `Equipos`, `Departamentos` y `Servicios TI`. Dejo marcada **Proteger el contenedor contra eliminación accidental**.

Los usuarios van a `Usuarios`, los equipos a `Equipos`, los grupos de cada departamento a `Departamentos` y mi cuenta de administración a `Servicios TI`. Los equipos que se unan al dominio caen por defecto en el contenedor `Computers` y ese no admite GPO. Para que vayan a `Equipos` cambio el destino por defecto:

```powershell
redircmp "OU=Equipos,DC=lab,DC=internal"
# Los equipos nuevos se crean en la OU Equipos
```

## Grupos y usuarios

Los grupos y los usuarios salen de dos CSV porque son 15 objetos del mismo tipo. Copio [grupos.csv](../solucion/dominio/grupos.csv) y [usuarios.csv](../solucion/dominio/usuarios.csv) a `C:\Lab\dominio\`. Son archivos de datos que lee `Import-Csv` y por eso no llevan el pie de opciones.

Los cinco grupos son `GG-Direccion`, `GG-Administracion`, `GG-Ventas`, `GG-Soporte` y `GG-TI`, globales y de seguridad, y van a la OU `Departamentos`. Los usuarios van a `Usuarios` y cada uno pertenece al grupo de su departamento.

Pido la contraseña inicial con `Read-Host` para que no quede escrita en ningún sitio:

```powershell
$dn = (Get-ADDomain).DistinguishedName
# Raíz del dominio para las rutas de las OU
$clave = Read-Host 'Contraseña inicial' -AsSecureString
# Se teclea sin mostrarla y vale para los 10 usuarios
foreach ($g in Import-Csv 'C:\Lab\dominio\grupos.csv' -Encoding UTF8) { New-ADGroup -Name $g.Nombre -GroupScope Global -GroupCategory Security -Description $g.Descripcion -Path "OU=Departamentos,$dn" }
# Crea los 5 grupos
foreach ($u in Import-Csv 'C:\Lab\dominio\usuarios.csv' -Encoding UTF8) { New-ADUser -Name "$($u.Nombre) $($u.Apellidos)" -SamAccountName $u.Usuario -UserPrincipalName "$($u.Usuario)@lab.internal" -GivenName $u.Nombre -Surname $u.Apellidos -Title $u.Puesto -Path "OU=Usuarios,$dn" -AccountPassword $clave -Enabled $true -ChangePasswordAtLogon $true; Add-ADGroupMember -Identity $u.Grupo -Members $u.Usuario }
# Crea los 10 usuarios con cambio de contraseña obligatorio al entrar y los mete en su grupo
```

Creo también mi cuenta de administración en **Servicios TI** con **Nuevo > Usuario**: nombre de inicio de sesión `ciaoyaniz`, contraseña tecleada en la ventana y **La contraseña nunca expira**. En **Miembro de** la añado a **Admins. del dominio** y desde ahora entro a la VM como `LAB\ciaoyaniz`.

```powershell
(Get-ADUser -Filter * -SearchBase "OU=Usuarios,DC=lab,DC=internal").Count
# Tiene que responder 10
(Get-ADGroup -Filter 'Name -like "GG-*"').Count
# Tiene que responder 5
```

## Recursos para la GPO

La GPO necesita una imagen de fondo y una carpeta de destino para los documentos redirigidos, las dos en recursos compartidos ocultos. Creo las carpetas y las comparto con permisos de compartición amplios y NTFS ajustado:

```powershell
New-Item -ItemType Directory -Force 'C:\Sistema\Recursos', 'C:\Sistema\Redirigidas' | Out-Null
# Crea las dos carpetas
icacls 'C:\Sistema\Recursos' /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-11:(OI)(CI)RX'
# Lectura para los usuarios autenticados: el fondo lo tiene que leer cada usuario
icacls 'C:\Sistema\Redirigidas' /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' '*S-1-3-0:(OI)(CI)(IO)F' '*S-1-5-11:(RD,AD,RA,X,RC)'
# Cada usuario crea su carpeta y solo él es dueño de lo que hay dentro
$autenticados = (New-Object Security.Principal.SecurityIdentifier 'S-1-5-11').Translate([Security.Principal.NTAccount]).Value
# Nombre del grupo Usuarios autentificados a partir de su SID, porque New-SmbShare no acepta el SID
New-SmbShare -Name 'Recursos$' -Path 'C:\Sistema\Recursos' -ReadAccess $autenticados
# Recurso oculto de solo lectura para el fondo
New-SmbShare -Name 'Redirigidas$' -Path 'C:\Sistema\Redirigidas' -ChangeAccess $autenticados
# Recurso oculto para los documentos
```

`New-SmbShare` pide el nombre del grupo y no su SID, y en Windows en español se llama **Usuarios autentificados**, con la letra f. Por eso lo saco del SID `S-1-5-11` y no lo escribo a mano.

El `$` del final oculta los recursos en la red. El fondo es una imagen de 1920 x 1080 que dibujo con .NET:

```powershell
Add-Type -AssemblyName System.Drawing
# Carga la librería de dibujo de .NET
$imagen = New-Object System.Drawing.Bitmap 1920, 1080
# Lienzo de 1920 x 1080
$lienzo = [System.Drawing.Graphics]::FromImage($imagen)
# Objeto para dibujar sobre el lienzo
$lienzo.Clear([System.Drawing.Color]::FromArgb(31, 41, 55))
# Rellena el fondo con un gris azulado
$lienzo.DrawString('lab.internal', (New-Object System.Drawing.Font('Segoe UI', 64, [System.Drawing.FontStyle]::Bold)), [System.Drawing.Brushes]::White, 120, 440)
# Escribe el nombre del dominio en grande
$imagen.Save('C:\Sistema\Recursos\fondo.png', [System.Drawing.Imaging.ImageFormat]::Png)
# Guarda el fondo en la carpeta que lee la GPO
```

## GPO de escritorio

> [!info] Cómo se aplican las GPO
> Una **GPO** es un conjunto de ajustes que se enlaza a un sitio, un dominio o una OU. El cliente las aplica en ese orden y la más cercana al objeto gana. La parte de usuario se aplica cuando el usuario inicia sesión y la de equipo cuando arranca el equipo. Enlazo la mía a `Usuarios` y no al dominio para que mi cuenta de administración no quede con el Panel de control bloqueado.

En **Herramientas > Administración de directivas de grupo** voy a **Bosque > Dominios > lab.internal > Usuarios** y con el botón derecho elijo **Crear un GPO en este dominio y vincularlo aquí...** con el nombre `GPO-Usuarios-Escritorio`. La edito y toco solo la **Configuración de usuario**:

| Ruta dentro de **Directivas** | Valor |
|---|---|
| **Plantillas administrativas > Escritorio > Escritorio > Fondo de escritorio** | **Habilitada**, nombre del fondo `\\vm-win-dc01\Recursos$\fondo.png` y estilo **Rellenar** |
| **Plantillas administrativas > Panel de control > Prohibir el acceso al Panel de control y a la configuración de PC** | **Habilitada** |
| **Configuración de Windows > Redirección de carpetas > Documentos** | **Básica: redirigir la carpeta de todos al mismo destino**, **Crear una carpeta para cada usuario en la ruta raíz** y ruta raíz `\\vm-win-dc01\Redirigidas$` |

Con la redirección los **Documentos** de cada usuario viven en el servidor y no en el equipo, así que los ve desde cualquier PC del dominio.

```powershell
Get-GPO -Name 'GPO-Usuarios-Escritorio' | Select-Object DisplayName, GpoStatus
# Tiene que salir la GPO con el estado AllSettingsEnabled
(Get-GPInheritance -Target 'OU=Usuarios,DC=lab,DC=internal').GpoLinks | Select-Object DisplayName, Enabled
# Tiene que salir enlazada a Usuarios y habilitada
```

La prueba en un cliente la hago en el [PASO 3](03-configurar-dhcp-dns.md), porque todavía no hay ningún equipo unido al dominio.

Siguiente: [PASO 3: Configurar DHCP y DNS](03-configurar-dhcp-dns.md)
