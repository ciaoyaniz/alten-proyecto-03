# Da de alta vm-w11-cli01 en Zabbix 7.4 con su API: grupo y host. Solo crea lo que falta.
param([pscredential]$Credencial, [string]$Url = 'http://192.168.60.62:8080/api_jsonrpc.php')

$ErrorActionPreference = 'Stop'
$script:token = $null
function Invoke-Zbx($metodo, $params) {
    $cuerpo = @{ jsonrpc = '2.0'; method = $metodo; params = $params; id = 1 } | ConvertTo-Json -Depth 30 -Compress
    $cab = @{}
    if ($script:token) { $cab['Authorization'] = "Bearer $($script:token)" }
    $r = Invoke-WebRequest -UseBasicParsing -Uri $Url -Method Post -ContentType 'application/json-rpc' -Headers $cab -Body ([Text.Encoding]::UTF8.GetBytes($cuerpo)) -TimeoutSec 60
    $j = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) | ConvertFrom-Json
    if ($j.error) { throw "$metodo : $($j.error.message) $($j.error.data)" }
    , $j.result
}

if (-not $Credencial) {
    $u = Read-Host 'Usuario de Zabbix (Intro = Admin)'
    if (-not $u) { $u = 'Admin' }
    $Credencial = New-Object pscredential($u, (Read-Host 'Clave de Zabbix (no se ve al escribir)' -AsSecureString))
}
$script:token = Invoke-Zbx 'user.login' @{ username = $Credencial.UserName; password = $Credencial.GetNetworkCredential().Password }

try {
    $h = 'vm-w11-cli01'
    $g = Invoke-Zbx 'hostgroup.get' @{ output = @('groupid'); filter = @{ name = @('Clientes Windows') } }
    if ($g.Count) { $gid = $g[0].groupid } else { $gid = (Invoke-Zbx 'hostgroup.create' @{ name = 'Clientes Windows' }).groupids[0]; Write-Output 'CREADO  grupo Clientes Windows' }
    $x = Invoke-Zbx 'host.get' @{ output = @('hostid'); filter = @{ host = @($h) } }
    if ($x.Count) { Write-Output "YA EXISTE  host $h" }
    else {
        $t = Invoke-Zbx 'template.get' @{ output = @('templateid'); filter = @{ host = @('Windows by Zabbix agent') } }
        if (-not $t.Count) { throw 'No encuentro la plantilla Windows by Zabbix agent' }
        $hid = (Invoke-Zbx 'host.create' @{
                host = $h; groups = @(@{ groupid = $gid }); templates = @(@{ templateid = $t[0].templateid })
                interfaces = @(@{ type = 1; main = 1; useip = 1; ip = '192.168.60.220'; dns = ''; port = '10050' })
            }).hostids[0]
        Write-Output "CREADO  host $h ($hid)"
    }
    Write-Output 'ALTA TERMINADA'
}
finally { try { [void](Invoke-Zbx 'user.logout' @()) } catch {} }

# Opciones configuradas:
# ----------------------
# Read-Host -AsSecureString -> la contraseña no se ve ni se guarda
# ip 192.168.60.220 -> la reserva DHCP del cliente
# user.logout en finally -> cierra la sesión de la API aunque algo falle
