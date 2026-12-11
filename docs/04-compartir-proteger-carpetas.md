# PASO 4: Compartir y proteger carpetas

Creo el recurso compartido `\\vm-win-dc01\Empresa\Departamentos` con una carpeta por departamento. Cada grupo escribe solo en la suya, los accesos quedan auditados y lo pruebo desde el cliente.

## Rol y carpetas

Este apartado es en `vm-win-dc01`. En **Administrador del servidor > Administrar > Agregar roles y características** instalo **Servicios de archivos y almacenamiento > Servicios de archivo y de iSCSI > Servidor de archivos**. Después creo `C:\Empresa\Departamentos` con una subcarpeta por grupo: `Direccion`, `Administracion`, `Ventas`, `Soporte` y `TI`.

## Recurso compartido

En **Servicios de archivos y almacenamiento > Recursos compartidos > Tareas > Nuevo recurso compartido...** elijo **Recurso compartido SMB: rápido** y sigo el asistente:

| Pantalla | Valor |
|---|---|
| **Ubicación del recurso compartido** | **Escriba una ruta personalizada**: `C:\Empresa` |
| **Nombre del recurso compartido** | `Empresa` |
| **Configuración** | **Habilitar la enumeración basada en el acceso** marcada |
| **Permisos** | **Personalizar permisos...**: quito los de por defecto y dejo **Administradores** con **Control total** y **Usuarios autentificados** con **Cambiar** |

Comparto la raíz `C:\Empresa` y no cada carpeta para tener una sola entrada de red. La enumeración basada en el acceso hace que cada usuario solo vea las carpetas a las que tiene acceso. Doy **Cambiar** a los usuarios autenticados y no **Lectura** porque con dos capas de permisos manda la más restrictiva, y con solo lectura nadie podría escribir aunque su NTFS lo permitiera.

> [!info] Cómo se combinan los permisos de compartición y los NTFS
> Un recurso compartido tiene dos capas de permisos. Los de compartición solo cuentan cuando se entra por la red y los NTFS cuentan siempre. Cuando un usuario accede por la red Windows aplica los dos y **gana el más restrictivo**. Por eso lo habitual es dar a la compartición un permiso amplio y dejar que el NTFS decida quién entra a cada carpeta.

![Permisos de compartición y NTFS](../img/permisos-efectivos.svg)

> ***Diagrama 03:*** la compartición hace de puerta y el NTFS decide dentro, y el permiso efectivo es siempre el más restrictivo de los dos.

## Permisos NTFS

Para los NTFS uso `icacls` porque son seis carpetas con el mismo patrón. Corto la herencia en `C:\Empresa` y dejo solo `SYSTEM`, los administradores y `GG-TI` porque puede modificar todo. Después doy a cada grupo **Modificar** en su carpeta y a los usuarios autenticados solo la lista de `Departamentos`, para que puedan entrar por la ruta:

```powershell
icacls C:\Empresa /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' 'LAB\GG-TI:(OI)(CI)M'
# Quita la herencia del disco y deja a SYSTEM, administradores y GG-TI
icacls C:\Empresa\Departamentos /grant:r '*S-1-5-11:(RX)'
# Los usuarios autenticados ven la lista de departamentos pero no entran en los ajenos
icacls C:\Empresa\Departamentos\Ventas /grant:r 'LAB\GG-Ventas:(OI)(CI)M'
# Repito este comando con cada carpeta y su grupo: Direccion, Administracion, Soporte y TI
```

Muestro los permisos de una carpeta para comprobarlos:

```powershell
icacls C:\Empresa\Departamentos\Ventas
# Tiene que salir GG-Ventas con (OI)(CI)(M) y GG-TI, SYSTEM y administradores heredados
```

## Auditoría de accesos

La auditoría tiene dos partes. Primero activo la subcategoría **Sistema de archivos** de la política de auditoría y después marco qué accesos de `Departamentos` se registran.

```powershell
auditpol /set /subcategory:"{0CCE921D-69AE-11D9-BED3-505054503030}" /success:enable /failure:enable
# Registra los accesos correctos y los denegados al sistema de archivos
```

Uso el GUID de la subcategoría y no su nombre porque el nombre cambia con el idioma. La segunda parte es en la carpeta: **Propiedades de Departamentos > Seguridad > Opciones avanzadas > Auditoría > Agregar** con estos valores:

| Campo | Valor |
|---|---|
| **Entidad de seguridad** | **Todos** |
| **Tipo** | **Correcto** |
| **Se aplica a** | **Esta carpeta, subcarpetas y archivos** |
| **Permisos básicos** | **Modificar** |

Repito el mismo asistente con **Tipo: Error** y los permisos **Lectura** y **Escritura**, para que también se registren los accesos denegados.

## Probar el acceso

Este apartado es en `vm-w11-cli01`. Inicio sesión como `LAB\sara.lopez` y monto la ruta en PowerShell. Sara es de `GG-Ventas` y tiene que poder escribir en `Ventas` pero no entrar en `TI`:

```powershell
net use S: \\vm-win-dc01\Empresa\Departamentos
# Tiene que responder que el comando se ha completado correctamente
'prueba' | Set-Content S:\Ventas\prueba.txt
# Tiene que crear el archivo sin error
Get-ChildItem S:\TI
# Tiene que fallar con un acceso denegado
```

Compruebo la auditoría en PowerShell de `vm-win-dc01`:

```powershell
Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4663 } -MaxEvents 3 | Select-Object TimeCreated, Id
# Tiene que salir el acceso de sara.lopez a prueba.txt
Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4656 } -MaxEvents 3 | Select-Object TimeCreated, Id
# Tiene que salir el intento fallido sobre la carpeta TI
```

Siguiente: [PASO 5: Diagnosticar problemas de red](05-diagnosticar-problemas-red.md)
