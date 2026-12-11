param(
    [string]$Destino = '192.168.60.62',
    [string]$Registro = 'C:\Lab\logs\comprobar-zabbix.log'
)

$ErrorActionPreference = 'Stop'

function Probar-Puerto($puerto) {
    $cliente = New-Object System.Net.Sockets.TcpClient
    try {
        $intento = $cliente.ConnectAsync($Destino, $puerto)
        return ($intento.Wait(3000) -and $cliente.Connected)
    } catch {
        return $false
    } finally {
        $cliente.Close()
    }
}

$ping = Test-Connection -ComputerName $Destino -Count 2 -Quiet
$web = Probar-Puerto 8080
$servidor = Probar-Puerto 10051
$estado = if ($ping -and $web -and $servidor) { 'OK' } else { 'FALLO' }
$linea = "{0} {1} ping={2} frontend8080={3} server10051={4}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $estado, $ping, $web, $servidor

New-Item -ItemType Directory -Force (Split-Path $Registro) | Out-Null
Add-Content -Path $Registro -Value $linea -Encoding UTF8

if ($estado -eq 'FALLO') {
    eventcreate.exe /L APPLICATION /T WARNING /SO LabZabbix /ID 900 /D "$linea" | Out-Null
}
Write-Output $linea

# Opciones configuradas:
# ----------------------
# Test-Connection -Quiet -> true o false según haya respuesta al ping
# ConnectAsync + Wait(3000) -> prueba el puerto con 3 s de espera como mucho
# 8080 y 10051 -> frontend y server de Zabbix
# eventcreate /ID 900 -> deja un aviso en el registro de Aplicación; admite Id de 1 a 1000
# Add-Content -> una línea por ejecución en comprobar-zabbix.log
