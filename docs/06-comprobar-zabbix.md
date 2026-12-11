# PASO 6: Comprobar Zabbix

La consigna pide un Zabbix funcionando y no repetir la instalación, así que reutilizo el de `vm-ubu-zbx` del proyecto 2. Mantengo la rama 7.4 porque es la que ya tiene instalada y server, frontend y agentes tienen que ser de la misma rama. En este paso compruebo que responde y creo mi usuario con permisos limitados.

## Comprobar el Zabbix

Este apartado es en `vm-ubu-zbx`. Enciendo la VM y conecto VS Code con **Remote-SSH** al host `vm-ubu-zbx` con la clave `pc-windows` del proyecto 1, porque no se vuelve a crear. Creo la carpeta de trabajo `~/alten-proyecto-03` y la abro en VS Code.

En la terminal de VS Code compruebo que el frontend contesta por la red y que la API es de la rama 7.4:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.60.62:8080/
# Tiene que responder 200: el frontend contesta
curl -s -H 'Content-Type: application/json-rpc' -d '{"jsonrpc":"2.0","method":"apiinfo.version","params":{},"id":1}' http://192.168.60.62:8080/api_jsonrpc.php
# Tiene que devolver un resultado 7.4.x, y apiinfo.version es el único método que no pide autenticación
ss -ltn | grep -E ':(8080|10051) '
# Tienen que salir el frontend en el 8080 y el server en el 10051 escuchando
```

El server de Zabbix y el frontend están en Docker Compose del proyecto 2. Si algún contenedor estuviera parado lo veo con `docker compose ps` desde la carpeta de ese proyecto y lo arranco con `docker compose up -d`.

Desde el navegador del PC abro http://192.168.60.62:8080 e inicio sesión con `Admin`. La versión sale abajo de la página y tiene que ser 7.4.x.

## Usuario con permisos limitados

El usuario `Admin` lo dejo para configurar y creo `ciaoyaniz` para consultar. Primero necesito el grupo de hosts donde irá el servidor Windows. En **Data collection > Host groups > Create host group** pongo el nombre `Servidores Windows`.

Después creo el grupo de usuarios en **Users > User groups > Create user group**:

- **Group name**: `Operadores Windows`.
- Pestaña **Host permissions**: en **Host groups** elijo `Servidores Windows` con el permiso **Read**.

El grupo de usuarios decide qué hosts ve y el rol decide qué pantallas puede usar. En **Users > Users > Create user** relleno:

| Campo | Valor |
|---|---|
| **Username** | `ciaoyaniz` |
| **Groups** | `Operadores Windows` |
| **Password** | la tecleo en su campo y la repito en **Password (once again)** |
| **Role** | `User role` |

El rol `User role` es de tipo **User** y no tiene acceso a **Data collection** ni a **Administration**. Con el permiso **Read** del grupo ve los datos de los hosts pero no puede cambiarlos. Eso es mínimo privilegio para consultar.

Compruebo el usuario abriendo una ventana privada del navegador con http://192.168.60.62:8080. Entro como `ciaoyaniz` y el menú tiene que mostrar **Monitoring** pero no **Data collection** ni **Administration**.

El grupo todavía no enseña ningún host porque el servidor Windows se añade en el [PASO 7](07-monitorizar-servidor.md).

Siguiente: [PASO 7: Monitorizar el servidor](07-monitorizar-servidor.md)
