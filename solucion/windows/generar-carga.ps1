param(
    [double]$Minutos = 6
)

$ErrorActionPreference = 'Stop'

$fin = (Get-Date).AddMinutes($Minutos)
$nucleos = [Environment]::ProcessorCount
Write-Host "Carga al 100 % en $nucleos CPU hasta las $($fin.ToString('HH:mm:ss'))"

$trabajos = 1..$nucleos | ForEach-Object {
    Start-Job -ArgumentList $fin -ScriptBlock {
        param($limite)
        while ((Get-Date) -lt $limite) { [math]::Sqrt(12345.678) | Out-Null }
    }
}
$trabajos | Wait-Job | Remove-Job
Write-Host 'Carga terminada'

# Opciones configuradas:
# ----------------------
# param $Minutos -> duración de la carga; con 6 min el trigger de 3 min tiene tiempo de saltar
# ProcessorCount -> un trabajo por CPU para llegar al 100 %
# Start-Job -> cada bucle va en su proceso aparte
# Wait-Job | Remove-Job -> espera al final y limpia
