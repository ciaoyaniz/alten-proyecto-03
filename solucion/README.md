# Mini infraestructura corporativa con Windows Server y Zabbix

Tercera y última parte del proyecto integrador "La red de una pequeña empresa". Esta carpeta reúne los archivos que se copian a las máquinas: los CSV del dominio, el script programado y el de carga para `vm-win-dc01`, y el informe de alertas en Python para `vm-ubu-zbx`.

## Dónde va cada cosa

- `vm-win-dc01` recibe los CSV en `C:\Lab\dominio\` y los dos scripts en `C:\Lab\scripts\`. Las VM Windows ven esta carpeta por la carpeta compartida de VMware (`\\vmware-host\Shared Folders\solucion`).
- `vm-ubu-zbx` recibe `.env` y `zabbix/informe-alertas.py` en `~/alten-proyecto-03`, respetando las carpetas.
- El `.env` lleva el token de la API vacío: se escribe en el editor y el archivo se protege con `chmod 600`.

## Qué hay en la solución

| Archivo | Dónde se usa | Qué hace |
|---|---|---|
| `.env` | `vm-ubu-zbx` | Datos del informe de alertas: URL del frontend, usuario, token de la API y días del informe |
| `dominio/grupos.csv` | `vm-win-dc01` | Los 5 grupos globales del dominio |
| `dominio/usuarios.csv` | `vm-win-dc01` | Los 10 usuarios y el grupo de cada uno |
| `windows/comprobar-zabbix.ps1` | `vm-win-dc01` | Comprueba `ping`, 8080 y 10051 hacia `vm-ubu-zbx` y deja el resultado en un registro |
| `windows/generar-carga.ps1` | `vm-win-dc01` | Genera carga de CPU al 100 % durante unos minutos |
| `windows/instalar-agente-cliente.ps1` | `vm-w11-cli01` | Instala Zabbix Agent 2 y abre el `10050` solo a `vm-ubu-zbx` |
| `zabbix/alta-cliente.ps1` | PC | Da de alta `vm-w11-cli01` en Zabbix con su API |
| `zabbix/importar-vm-win-dc01.yaml` | Frontend de Zabbix, **Data collection > Hosts > Import** | `vm-win-dc01` ya terminado, con sus macros, items y triggers, para rehacerlo si reinstalo Zabbix |
| `zabbix/informe-alertas.py` | `vm-ubu-zbx` | Pide a la API de Zabbix las alertas de los últimos días y escribe el informe |
