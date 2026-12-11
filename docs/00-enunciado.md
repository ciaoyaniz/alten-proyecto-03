# Práctica: Mini infraestructura corporativa con Windows Server y Zabbix

## 1. Contexto

La mayoría de las empresas apoyan su red interna en un dominio de Active Directory: un servidor Windows que autentica a los usuarios, reparte direcciones, resuelve nombres y sirve las carpetas compartidas. Quien administra esa red necesita además saber diagnosticar un fallo de conectividad y enterarse de que algo va mal antes de que lo note el usuario.

Esta práctica es la **tercera y última parte** del proyecto integrador **"La red de una pequeña empresa"**. Parte de la red `192.168.60.0/24` de los proyectos anteriores: la aplicación y su base de datos del proyecto 1 (`vm-ubu-app` y `vm-ubu-pgsql`) y el Zabbix del proyecto 2 (`vm-ubu-zbx`), con sus avisos por correo y sus tickets de Jira.

En esta práctica se añade a esa red un servidor Windows como controlador de dominio con sus servicios de red y un cliente unido al dominio. El Zabbix del proyecto 2 pasa a vigilar también el servidor Windows. El proyecto final reúne todas las piezas en una **mini infraestructura corporativa**.

## 2. Objetivos de aprendizaje

Al finalizar la práctica, la persona será capaz de:

1. Montar un servidor Windows desde cero y dejarlo configurado para producción (red, nombre, hora, acceso remoto y firewall).
2. Explicar los fundamentos de un dominio y crear uno con Active Directory: roles, unidades organizativas, usuarios, grupos y políticas.
3. Configurar los servicios de red habituales de un entorno corporativo: DHCP y DNS.
4. Administrar recursos compartidos combinando permisos NTFS y de compartición, y auditar los accesos.
5. Diagnosticar problemas reales de conectividad con las herramientas del sistema.
6. Montar un entorno de monitorización con Zabbix, añadir hosts y agentes y recopilar métricas.
7. Crear triggers y alertas, y comprobar que detectan un fallo provocado.

## 3. Componentes del proyecto

La práctica usa **dos máquinas virtuales nuevas**: el controlador de dominio `vm-win-dc01` y el cliente `vm-w11-cli01`. Las dos se suman a `vm-ubu-zbx`, la VM Linux del proyecto 2 y la encargada de vigilar el servidor Windows.

![Arquitectura del laboratorio: vm-w11-cli01 inicia sesión y abre las carpetas de vm-win-dc01, el server de vm-ubu-zbx pregunta al agente del DC por el 10050 y avisa por Gmail, y la tarea programada del DC comprueba a Zabbix](../img/arquitectura.svg)

> ***Diagrama 01:*** el server de `vm-ubu-zbx` pregunta al agente de `vm-win-dc01` por el `10050` y avisa al supervisor por Gmail. En el otro sentido una tarea programada del DC comprueba cada 5 minutos que Zabbix sigue vivo.

| Elemento | Función |
|---|---|
| PC con Windows (`192.168.60.1`) | VMware Workstation, el Escritorio remoto del servidor, VS Code con Remote - SSH hacia `vm-ubu-zbx` y el navegador del frontend de Zabbix |
| `vm-win-dc01` (`192.168.60.80`) | Windows Server 2022 Standard Evaluation con experiencia de escritorio (21H2, build 20348.587). Controlador del dominio `lab.internal` con AD DS, DNS, DHCP, servidor de archivos, GPO y Zabbix Agent 2 7.4.16. 4 GB RAM · 1 vCPU · 50 GB |
| `vm-w11-cli01` (`192.168.60.220`, reserva DHCP) | Windows 11 Pro 26H2 (build 26300) unido al dominio para probar el inicio de sesión, las GPO y las carpetas compartidas. 4 GB RAM · 2 vCPU · 80 GB |
| `vm-ubu-zbx` (`192.168.60.62`) | La VM Linux del proyecto 2: Ubuntu Server 24.04 con Zabbix server 7.4.16, el frontend y MySQL 8.4 en Docker Compose. Tiene la carpeta `~/alten-proyecto-03` con el informe de alertas y el [.env](../solucion/.env). 3 GB RAM · 1 vCPU · 25 GB |
| `vm-ubu-app` (`192.168.60.60`) y `vm-ubu-pgsql` (`192.168.60.61`) | Las máquinas del proyecto 1 con el agente de Zabbix del proyecto 2. El DNS del dominio las resuelve por su nombre |

- **Red**: cada VM tiene el Adaptador 1 en NAT (VMnet8, con la IP que da su DHCP) para salir a Internet y el Adaptador 2 en Sólo host (VMnet1, `192.168.60.0/24`, sin DHCP de VMware). En `vm-ubu-zbx` son `ens33` y `ens34` y en las VM Windows se llaman `NAT` y `LAB`. El DHCP de `vm-win-dc01` tiene el ámbito de la `.100` a la `.229` con la `.100` a la `.109` excluida para futuras IP fijas y la reserva `.220` para el cliente. Las IP fijas de los proyectos (`.60` a `.67` y `.80`) quedan fuera del ámbito.
- **Dominio**: `lab.internal` con el nombre NetBIOS `LAB`. `vm-win-dc01` es su DNS y el de todos los equipos del dominio.
- **Puertos**: Escritorio remoto en el `3389`, DNS en el `53`, SMB en el `445`, el agente de Zabbix en el `10050` (solo abierto a `vm-ubu-zbx`), el server de Zabbix en el `10051` y el frontend en el `8080`.
- **Archivos**: las VM Windows usan la carpeta `C:\Lab` y `vm-ubu-zbx` usa `~/alten-proyecto-03`. Windows se configura por la interfaz y se comprueba en PowerShell.

## 4. Infraestructura previa

- Los proyectos 1 y 2 terminados: las VM Linux en la red `192.168.60.0/24` y Zabbix funcionando en `vm-ubu-zbx`, con el media type de correo por Gmail ya configurado.
- El PC con la clave SSH y la entrada `Host vm-ubu-zbx` del archivo `config` de SSH del proyecto 2, y VS Code con la extensión Remote - SSH.
- PC con VMware Workstation y RAM para `vm-win-dc01`, `vm-w11-cli01` y `vm-ubu-zbx` a la vez (11 GB libres). Las VM del proyecto 1 solo hace falta encenderlas cuando se prueban.
- ISO de Windows Server 2022 (la versión de evaluación sirve).
- ISO de Windows 11 Pro o Enterprise para el equipo cliente (las ediciones Home no se unen a un dominio).
- La cuenta de correo del proyecto 2 para recibir las alertas de Zabbix.

## 5. Enunciado

La práctica se organiza en cuatro bloques. Los tres primeros se trabajan por separado y el cuarto los integra.

> [!warning] Orden de los pasos
> Las tareas 1.1 a 3.4 son los pasos 1 a 9, numerados seguidos. El cliente se crea en el PASO 3, cuando el DHCP ya reparte, y la GPO de la tarea 1.2 se prueba entonces. El bloque 4 no tiene pasos propios y su comprobación va al final del PASO 9.

### Bloque 1 · Windows Server

#### Tarea 1.1 · Instalación y configuración básica

**Objetivo:** aprender a montar un servidor Windows desde cero.

1. Instalar Windows Server 2022 con experiencia de escritorio en una VM.
2. Configurar:
    - Dirección IP fija.
    - Nombre del equipo.
    - Zona horaria.
    - Servicios básicos (RDP, firewall, etc.).
3. Crear un snapshot inicial.

#### Tarea 1.2 · Dominio de Active Directory

**Objetivo:** entender los fundamentos de dominio, roles y políticas.

1. Instalar el rol **Servicios de dominio de Active Directory** (AD DS).
2. Promocionar el servidor a **controlador de dominio (DC)** del dominio `lab.internal`.
3. Crear la estructura de unidades organizativas (OU): *Usuarios*, *Equipos*, *Departamentos* y *Servicios TI*.
4. Crear 10 usuarios y 5 grupos.
5. Aplicar una GPO sencilla:
    - Cambiar el fondo de pantalla.
    - Redirigir carpetas (*Documentos*).
    - Bloquear el Panel de control, etc.

#### Tarea 1.3 · Servicios de red

**Objetivo:** manejar los servicios típicos de un entorno corporativo.

1. DHCP:
    - Crear un ámbito (*scope*) en la red `192.168.60.0/24`.
    - Configurar reservas y exclusiones (las IP fijas de los proyectos 1 y 2 quedan fuera del reparto).
2. DNS:
    - Crear zonas directas e inversas.
    - Añadir registros A y CNAME (las máquinas de los proyectos 1 y 2 incluidas).
3. Crear el cliente Windows 11 `vm-w11-cli01`, darle la reserva DHCP y unirlo al dominio.

#### Tarea 1.4 · Servidor de archivos y permisos

**Objetivo:** administrar la seguridad y los recursos compartidos.

1. Crear un recurso compartido (por ejemplo `\\vm-win-dc01\Empresa\Departamentos`).
2. Configurar los permisos NTFS y de compartición:
    - Permisos por grupo.
    - Auditoría de accesos.
3. Probar el acceso desde una máquina cliente unida al dominio.

### Bloque 2 · Conectividad y troubleshooting

#### Tarea 2.1 · Diagnóstico de problemas

**Objetivo:** aprender a diagnosticar problemas reales.

1. Verificar la conectividad con `ping`, `tracert`, `nslookup` y `pathping`.
2. Simular fallos y solucionarlos:
    - DNS incorrecto.
    - IP duplicada.
    - Firewall bloqueando un puerto.
3. Documentar cada caso y su solución.

### Bloque 3 · Zabbix (virtualizado)

#### Tarea 3.1 · Servidor Zabbix

**Objetivo:** tener un entorno de monitorización funcional en el laboratorio.

1. Comprobar que el Zabbix de `vm-ubu-zbx` (proyecto 2) responde por web desde el PC.
2. Crear un usuario propio con permisos limitados.

#### Tarea 3.2 · Monitorizar las máquinas entre sí

**Objetivo:** aprender a añadir hosts y agentes y a recopilar métricas.

1. Instalar el **agente de Zabbix** en Windows Server.
2. Añadir el servidor Windows como host desde la consola de Zabbix.
3. Verificar la conectividad desde Zabbix (ping, puertos, etc.).
4. Monitorizar:
    - CPU.
    - RAM.
    - Disco.
    - Servicios de Windows (DHCP, DNS, AD DS).
    - Latencia entre máquinas.

#### Tarea 3.3 · Alertas y triggers

**Objetivo:** que Zabbix avise cuando el servidor Windows tenga un problema.

1. Crear un trigger de CPU por encima del 85 %.
2. Crear otro de espacio libre en disco por debajo del 10 %.
3. Crear una acción que envíe un correo a un supervisor.
4. Documentar las alertas recibidas.

#### Tarea 3.4 · Monitorización cruzada

**Objetivo:** que cada VM vigile a la otra.

1. Zabbix monitoriza Windows.
2. Windows hace ping y revisa la conectividad con Zabbix mediante un script programado.
3. Provocar un fallo controlado (por ejemplo, detener un servicio) y comprobar si Zabbix lo detecta.
4. Crear un informe de las alertas generadas.

### Bloque 4 · Proyecto final: «Mini infraestructura corporativa»

**Objetivo:** practicar todo lo anterior de forma integral, en una práctica completa de 2 a 3 días.

La entrega final reúne:

1. Dos máquinas virtuales: Windows Server y Linux con Zabbix.
2. Un cliente Windows unido al dominio.
3. Un dominio de Active Directory operativo.
4. Servicios en marcha: DHCP, DNS, carpetas compartidas, GPO, etc.
5. Monitorización con Zabbix funcionando.
6. Conectividad y alertas configuradas.

Con esta entrega queda terminado el proyecto integrador: las máquinas de los tres proyectos conviven en la red `192.168.60.0/24`, el dominio las resuelve por su nombre y un único Zabbix vigila todas.

## 6. Entregables

| Entregable | Descripción |
|---|---|
| Carpeta `docs/` | Este enunciado y un archivo por paso (`01-preparar-windows-server.md` a `10-comprobar-proyecto.md`) con lo realizado y los tres casos de diagnóstico con su resolución. El último es la comprobación final |
| Carpeta `img/` | El diagrama de la arquitectura y los de los pasos |
| Carpeta `solucion/` | Los CSV de usuarios y grupos (`dominio/`), el script programado y el de carga para Windows (`windows/`), el informe de alertas en Python (`zabbix/`), el [.env](../solucion/.env) del informe y el [README.md](../solucion/README.md) |

La entrega es individual.

## 7. Criterios de aceptación

- [ ] El servidor Windows tiene IP fija, nombre, zona horaria, RDP y firewall configurados, y existe un snapshot inicial.
- [ ] El servidor es controlador de dominio y el dominio tiene las cuatro OU, 10 usuarios y 5 grupos.
- [ ] La GPO se aplica en el cliente: fondo de pantalla, carpetas redirigidas y Panel de control bloqueado.
- [ ] El DHCP entrega direcciones del ámbito y respeta las reservas y las exclusiones.
- [ ] El DNS resuelve en directo y en inverso, con registros A y CNAME.
- [ ] El recurso compartido aplica los permisos por grupo, audita los accesos y es accesible desde el cliente del dominio.
- [ ] Los tres fallos simulados (DNS, IP duplicada y firewall) están diagnosticados, resueltos y documentados.
- [ ] Zabbix es accesible por web y hay un usuario propio con permisos limitados.
- [ ] Zabbix recibe del servidor Windows CPU, RAM, disco, estado de los servicios DHCP, DNS y AD DS y latencia.
- [ ] Los triggers de CPU y de disco saltan y la acción envía el correo al supervisor.
- [ ] El script programado de Windows comprueba la conectividad con Zabbix.
- [ ] Al detener un servicio, Zabbix lo detecta.

**Resultado final esperado:** una mini infraestructura corporativa con un dominio de Active Directory operativo, sus servicios de red y sus carpetas compartidas, un cliente unido al dominio y un Zabbix que monitoriza el conjunto y avisa por correo cuando algo falla.

## 8. Normas

- Los fallos se provocan siempre de forma controlada y dentro del laboratorio.
- Cada caso de troubleshooting se documenta con su diagnóstico y su solución.
- El proyecto final reutiliza el Zabbix ya instalado en el proyecto 2, sin repetir la instalación de la tarea 3.1.
- No escribir contraseñas en los archivos ni en las capturas. Se teclean en las ventanas que las piden.
- Las direcciones IP y los nombres de las máquinas son los de los proyectos 1 y 2 y los de la tabla de componentes.

## 9. Recursos

- [Microsoft · Active Directory Domain Services](https://learn.microsoft.com/es-es/windows-server/identity/ad-ds/get-started/virtual-dc/active-directory-domain-services-overview)
- [Microsoft · Servidor DHCP](https://learn.microsoft.com/es-es/windows-server/networking/technologies/dhcp/dhcp-top)
- [Microsoft · Directiva de grupo](https://learn.microsoft.com/es-es/previous-versions/windows/it-pro/windows-server-2012-r2-and-2012/hh831791%28v=ws.11%29)
- [Zabbix 7.4 · Instalación del agente en Windows](https://www.zabbix.com/documentation/7.4/en/manual/installation/install_from_packages/win_msi)
- [Zabbix 7.4 · Funciones de trigger](https://www.zabbix.com/documentation/7.4/en/manual/appendix/functions)
