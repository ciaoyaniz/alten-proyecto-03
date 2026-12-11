# Proyecto 03: Mini infraestructura corporativa con Windows Server y Zabbix

Un dominio de Active Directory con DNS, DHCP y carpetas compartidas, un cliente Windows 11 unido al dominio y el Zabbix del proyecto 02 vigilando también el servidor Windows. Es la tercera y última parte del proyecto integrador **La red de una pequeña empresa** del curso de ASIR de ALTEN, montado en VMware Workstation sobre la red solo anfitrión `192.168.60.0/24`.

![Arquitectura del proyecto 03](img/arquitectura.svg)

## Máquinas

| Máquina | IP | Función |
|---|---|---|
| `vm-win-dc01` | `192.168.60.80` | Windows Server: controlador del dominio `lab.internal`, DNS, DHCP y carpetas compartidas |
| `vm-w11-cli01` | `192.168.60.220` | Cliente Windows 11 unido al dominio |
| `vm-ubu-zbx` | `192.168.60.62` | Zabbix del proyecto 02 |

## Pasos

0. [Enunciado](docs/00-enunciado.md)
1. [Preparar Windows Server](docs/01-preparar-windows-server.md)
2. [Crear el dominio](docs/02-crear-dominio.md)
3. [Configurar DHCP y DNS](docs/03-configurar-dhcp-dns.md)
4. [Compartir y proteger carpetas](docs/04-compartir-proteger-carpetas.md)
5. [Diagnosticar problemas de red](docs/05-diagnosticar-problemas-red.md)
6. [Comprobar Zabbix](docs/06-comprobar-zabbix.md)
7. [Monitorizar el servidor](docs/07-monitorizar-servidor.md)
8. [Crear alertas](docs/08-crear-alertas.md)
9. [Monitorización cruzada](docs/09-monitorizacion-cruzada.md)
10. [Comprobar el proyecto](docs/10-comprobar-proyecto.md)

## Estructura

| Carpeta | Contenido |
|---|---|
| `docs/` | El enunciado y un documento por paso |
| `img/` | Los diagramas |
| `solucion/` | Todos los archivos que se copian a las máquinas, explicados en su [README](solucion/README.md) |

## Antes de montarlo

- El instalador de Zabbix Agent 2 para Windows no está en el repositorio. Se descarga de la página de Zabbix como explica el [PASO 7](docs/07-monitorizar-servidor.md).
- `mi_correo@gmail.com` es un marcador y va mi correo en su lugar.
- `ZBX_API_TOKEN` está vacío en el `.env` y se rellena con el token que crea el [PASO 9](docs/09-monitorizacion-cruzada.md).
- Las contraseñas del dominio no están en ningún archivo porque se escriben en su ventana al instalar.
