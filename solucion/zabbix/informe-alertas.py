#!/usr/bin/env python3
import json
import os
import sys
import urllib.request
from datetime import datetime, timedelta
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
SEVERIDADES = ["Sin clasificar", "Información", "Aviso", "Media", "Alta", "Desastre"]


def leer_env(ruta):
    datos = {}
    for linea in ruta.read_text(encoding="utf-8").splitlines():
        linea = linea.strip()
        if linea and not linea.startswith("#") and "=" in linea:
            clave, valor = linea.split("=", 1)
            datos[clave.strip()] = valor.strip()
    return datos


def llamar(url, token, metodo, parametros):
    cuerpo = json.dumps({"jsonrpc": "2.0", "method": metodo, "params": parametros, "id": 1}).encode()
    peticion = urllib.request.Request(
        url + "/api_jsonrpc.php",
        data=cuerpo,
        headers={"Content-Type": "application/json-rpc", "Authorization": "Bearer " + token},
    )
    with urllib.request.urlopen(peticion, timeout=15) as respuesta:
        datos = json.load(respuesta)
    if "error" in datos:
        raise RuntimeError(datos["error"].get("data") or datos["error"].get("message"))
    return datos["result"]


def formato(marca):
    return datetime.fromtimestamp(int(marca)).strftime("%Y-%m-%d %H:%M:%S")


def main():
    config = leer_env(RAIZ / ".env")
    config.update({k: v for k, v in os.environ.items() if k.startswith("ZBX_") or k == "INFORME_DIAS"})
    url = config.get("ZBX_URL", "").rstrip("/")
    token = config.get("ZBX_API_TOKEN", "")
    if not url or not token:
        sys.exit("Falta ZBX_URL o ZBX_API_TOKEN en el .env")
    dias = int(config.get("INFORME_DIAS", "7"))
    desde = int((datetime.now() - timedelta(days=dias)).timestamp())

    problemas = llamar(url, token, "event.get", {
        "output": ["eventid", "name", "clock", "severity", "r_eventid"],
        "selectHosts": ["host"],
        "source": 0,
        "object": 0,
        "value": 1,
        "time_from": desde,
        "sortfield": ["clock"],
        "sortorder": "ASC",
    })
    cierres = {}
    ids = [p["r_eventid"] for p in problemas if p["r_eventid"] != "0"]
    if ids:
        for evento in llamar(url, token, "event.get", {"output": ["eventid", "clock"], "eventids": ids}):
            cierres[evento["eventid"]] = evento["clock"]

    filas = []
    for p in problemas:
        host = ", ".join(h["host"] for h in p.get("hosts", [])) or "-"
        cierre = cierres.get(p["r_eventid"])
        filas.append("| {} | {} | {} | {} | {} |".format(
            formato(p["clock"]), host, p["name"], SEVERIDADES[int(p["severity"])],
            formato(cierre) if cierre else "abierto"))

    texto = ["# Informe de alertas", "",
             "Generado el {} con los problemas de los últimos {} días.".format(datetime.now().strftime("%Y-%m-%d %H:%M"), dias), "",
             "| Inicio | Host | Alerta | Severidad | Resuelta |", "|---|---|---|---|---|"]
    texto += filas or ["| - | - | Sin alertas en el periodo | - | - |"]
    texto.append("")
    destino = RAIZ / "informe"
    destino.mkdir(exist_ok=True)
    salida = destino / "alertas-{}.md".format(datetime.now().strftime("%Y%m%d"))
    salida.write_text("\n".join(texto), encoding="utf-8")
    print("\n".join(texto))
    print("Informe guardado en", salida)


if __name__ == "__main__":
    main()

# Opciones configuradas:
# ----------------------
# leer_env -> lee el .env sin librerías externas
# Authorization: Bearer -> el token de la API va en la cabecera, no en el cuerpo
# event.get value=1 -> solo eventos de problema
# selectHosts -> nombre del host de cada alerta
# r_eventid -> evento que cerró el problema; con 0 sigue abierto
# time_from -> ventana de INFORME_DIAS días
# variables ZBX_* del entorno -> pisan al .env, útil para probar
