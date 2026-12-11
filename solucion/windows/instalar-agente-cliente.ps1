# Instala Zabbix Agent 2 7.4.16 en vm-w11-cli01 y abre el 10050 y el eco solo a lo que hace falta.
# Se lanza en el cliente desde la carpeta compartida y pide permiso de administrador.
$ErrorActionPreference = 'Stop'
$nombre = 'zabbix_agent2-7.4.16-windows-amd64-openssl.msi'
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    # La sesión elevada puede no ver la carpeta compartida, así que trabaja con una copia local
    $copia = Join-Path $env:TEMP 'instalar-agente-cliente.ps1'
    Copy-Item -LiteralPath $PSCommandPath -Destination $copia -Force
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $nombre) -Destination $env:TEMP -Force
    Start-Process powershell -Verb RunAs -ArgumentList "-NoExit -NoProfile -ExecutionPolicy Bypass -File `"$copia`""
    return
}
try {
    if ($env:COMPUTERNAME -ne 'VM-W11-CLI01') { throw "Este script es solo para VM-W11-CLI01 y esto es $env:COMPUTERNAME" }
    $zbx = '192.168.60.62'
    $msi = Join-Path $env:TEMP $nombre
    if (-not (Get-Service 'Zabbix Agent 2' -ErrorAction SilentlyContinue)) {
        $origen = Join-Path $PSScriptRoot $nombre
        if ($origen -ne $msi) { Copy-Item -LiteralPath $origen -Destination $msi -Force }
        Write-Host 'Instalando el agente...'
        $firma = Get-AuthenticodeSignature $msi
        if ($firma.Status -ne 'Valid' -or $firma.SignerCertificate.Subject -notmatch 'Zabbix') { throw "La firma del MSI no es válida: $($firma.Status)" }
        $p = Start-Process msiexec -Wait -PassThru -ArgumentList "/i `"$msi`" /qn SERVER=$zbx HOSTNAME=vm-w11-cli01 LISTENPORT=10050 ENABLEPATH=1"
        if ($p.ExitCode -notin 0, 3010) { throw "msiexec ha terminado con el código $($p.ExitCode)" }
        Remove-Item $msi
    }
    Get-NetFirewallRule -DisplayName 'Zabbix Agent 2 listen port*' -ErrorAction SilentlyContinue | Disable-NetFirewallRule
    $regla = 'Zabbix Agent 2 desde vm-ubu-zbx'
    if (-not (Get-NetFirewallRule -DisplayName $regla -ErrorAction SilentlyContinue)) {
        [void](New-NetFirewallRule -DisplayName $regla -Direction Inbound -Action Allow -Protocol TCP -LocalPort 10050 -RemoteAddress $zbx -Profile Any)
    }
    Get-NetFirewallRule -Name 'FPS-ICMP4-ERQ-In*' | Enable-NetFirewallRule
    Set-Service 'Zabbix Agent 2' -StartupType Automatic
    Restart-Service 'Zabbix Agent 2'
    & "$env:ProgramFiles\Zabbix Agent 2\zabbix_agent2.exe" -V | Select-Object -First 1
    "servicio: $((Get-Service 'Zabbix Agent 2').Status)"
    Get-NetFirewallRule -DisplayName 'Zabbix Agent 2*' | Select-Object DisplayName, Enabled | Format-Table -AutoSize
    Write-Host 'INSTALACION TERMINADA' -ForegroundColor Green
}
catch { Write-Host "ERROR $($_.Exception.Message)" -ForegroundColor Red }

# Opciones configuradas:
# ----------------------
# Get-AuthenticodeSignature -> solo instala el MSI si lo ha firmado Zabbix
# SERVER=192.168.60.62 -> el agente solo acepta al servidor de Zabbix
# HOSTNAME=vm-w11-cli01 -> igual que el nombre del host en el frontend
# listen port deshabilitada -> la regla del MSI abre el 10050 a cualquier IP
# -RemoteAddress -> el 10050 solo se abre a vm-ubu-zbx
# FPS-ICMP4-ERQ-In -> el cliente responde al ping que mide Zabbix
