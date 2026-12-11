# PASO 10: Comprobar el proyecto

Este paso lo hago en `vm-win-dc01`, en `vm-ubu-zbx` y en el frontend de Zabbix. Cierro el proyecto con la comprobación final: dónde está cada secreto, el reinicio de las dos máquinas y los criterios de la consigna.

## Comprobación final

### Dónde está cada secreto

| Secreto | Dónde está | Cómo lo protejo |
|---|---|---|
| Contraseña de `Administrador` y de `LAB\ciaoyaniz` | No se guarda en ningún sitio | Se escribe en las ventanas de Windows y no en archivos |
| Contraseña inicial de los 10 usuarios | Se pide con `Read-Host` al crear los usuarios | Cada usuario la cambia al iniciar sesión |
| Contraseña de restauración (DSRM) | Se pide al promocionar el servidor | No se guarda en ningún archivo |
| Token de la API de Zabbix | [.env](../solucion/.env) de `vm-ubu-zbx` | `chmod 600` y caducidad |
| Contraseña de aplicación de Gmail | Medio de tipo correo de Zabbix, del proyecto 2 | Solo dentro de Zabbix |
| Contraseña de cifrado de `vm-w11-cli01` | La guardo yo | Sin ella la VM no arranca |

### Resiliencia

Reinicio `vm-win-dc01` y compruebo que todo vuelve solo:

```powershell
Get-Service NTDS, DNS, DHCPServer, 'Zabbix Agent 2' | Select-Object Name, Status, StartType
# Los cuatro tienen que salir Running y con inicio Automatic
Get-ScheduledTask -TaskName 'Comprobar Zabbix' | Select-Object TaskName, State
# La tarea tiene que seguir en Ready y comprobando cada 5 minutos
```

En el frontend, el icono **ZBX** de `vm-win-dc01` vuelve a verde en un par de minutos. Reinicio también `vm-ubu-zbx` y repito los `curl` del [PASO 6](06-comprobar-zabbix.md) para ver que el frontend y la API contestan.

### Resultado final

La mini infraestructura corporativa queda así:

1. Dos máquinas virtuales: `vm-win-dc01` con Windows Server 2022 y `vm-ubu-zbx` con Zabbix.
2. Un cliente `vm-w11-cli01` unido al dominio.
3. El dominio `lab.internal` con 4 OU, 10 usuarios y 5 grupos.
4. DHCP, DNS, carpetas compartidas y GPO funcionando.
5. Zabbix monitoriza el servidor Windows y avisa por correo.
6. La conectividad se vigila desde las dos máquinas y las alertas quedan en un informe.

Las máquinas de los tres proyectos conviven en `192.168.60.0/24`, el dominio las resuelve por su nombre y un único Zabbix vigila todas. La carpeta `solucion/` lleva su [README.md](../solucion/README.md) con la tabla de todos los archivos.

### Criterios de aceptación

| Criterio del enunciado | Cómo lo comprobé |
|---|---|
| IP fija, nombre, zona horaria, RDP y firewall, y snapshot inicial | Los comandos del [PASO 1](01-preparar-windows-server.md) y la instantánea `base-instalada` |
| Controlador de dominio con 4 OU, 10 usuarios y 5 grupos | `Get-ADDomain` y los recuentos del [PASO 2](02-crear-dominio.md) |
| GPO aplicada en el cliente | `gpresult /r /scope user` y el fondo, el Panel de control y los Documentos del [PASO 3](03-configurar-dhcp-dns.md) |
| DHCP con ámbito, reservas y exclusiones | `ipconfig /all` en el cliente y `Get-DhcpServerv4Lease` del PASO 3 |
| DNS directo e inverso con A y CNAME | Los `nslookup` del PASO 3 |
| Recurso compartido con permisos por grupo, auditoría y acceso desde el cliente | `net use`, la escritura permitida y denegada y los eventos 4663 y 4656 del [PASO 4](04-compartir-proteger-carpetas.md) |
| Tres fallos simulados y documentados | Los casos y la tabla resumen del [PASO 5](05-diagnosticar-problemas-red.md) |
| Zabbix por web y usuario con permisos limitados | `curl`, el navegador y la ventana privada del [PASO 6](06-comprobar-zabbix.md) |
| CPU, RAM, disco, servicios y latencia en Zabbix | **Monitoring > Latest data** del [PASO 7](07-monitorizar-servidor.md) |
| Triggers de CPU y disco y correo al supervisor | **Monitoring > Problems** y **Reports > Action log** del [PASO 8](08-crear-alertas.md) |
| Script programado de Windows contra Zabbix | El registro `comprobar-zabbix.log` del [PASO 9](09-monitorizacion-cruzada.md) |
| Al detener un servicio, Zabbix lo detecta | El problema `Servicio DHCP parado en vm-win-dc01` del [PASO 9](09-monitorizacion-cruzada.md) |
