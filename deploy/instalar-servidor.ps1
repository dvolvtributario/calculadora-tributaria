<#
  Instala a Calculadora IBS/CBS (Simples Nacional) no servidor da empresa.

  O que faz:
    1. Copia o JAR e o banco para a pasta de instalação (padrão C:\CalculadoraTributos)
    2. Cria a tarefa agendada "Calculadora Tributos", que sobe a aplicação junto com
       o Windows (mesmo sem ninguém logado) e reinicia se ela cair
    3. Libera a porta 8082 no Firewall somente para a rede local
    4. Inicia a aplicação

  Como usar (PowerShell COMO ADMINISTRADOR, no servidor, dentro da pasta do projeto):
    .\deploy\instalar-servidor.ps1
  Antes, gere o JAR:  .\mvnw.cmd package -DskipTests
  Rodar de novo atualiza a instalação (para a tarefa, copia os arquivos e reinicia).
#>
param(
    [string]$PastaInstalacao = "C:\CalculadoraTributos",
    [string]$JavaHome = $env:JAVA_HOME,
    [int]$Porta = 8082
)

$ErrorActionPreference = "Stop"
$NomeTarefa = "Calculadora Tributos"
$Projeto = Split-Path -Parent $PSScriptRoot

# --- verificações ---------------------------------------------------------
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { throw "Execute este script em um PowerShell aberto como Administrador." }

if (-not $JavaHome) {
    $JavaHome = Get-ChildItem "C:\Program Files\Microsoft", "C:\Program Files\Eclipse Adoptium", "C:\Program Files\Java" `
        -Directory -Filter "jdk-25*" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
}
$Java = Join-Path $JavaHome "bin\java.exe"
if (-not $JavaHome -or -not (Test-Path $Java)) {
    throw "Java 21 não encontrado. Instale o JDK 21 ou informe -JavaHome 'C:\caminho\do\jdk-21'."
}

$Jar = Join-Path $Projeto "target\api-simples-nacional.jar"
$Banco = Join-Path $Projeto "calculadora\db\calculadora-pro.db"
if (-not (Test-Path $Jar)) { throw "JAR não encontrado em $Jar. Rode antes: .\mvnw.cmd package -DskipTests" }
if (-not (Test-Path $Banco)) { throw "Banco não encontrado em $Banco. Gere o banco com o flyway:migrate antes." }

# --- para a versão em execução (se houver) ------------------------------
if (Get-ScheduledTask -TaskName $NomeTarefa -ErrorAction SilentlyContinue) {
    Write-Host "Parando a versão em execução..."
    Stop-ScheduledTask -TaskName $NomeTarefa -ErrorAction SilentlyContinue
}
Get-CimInstance Win32_Process -Filter "Name='java.exe'" |
    Where-Object { $_.CommandLine -like "*$PastaInstalacao*api-simples-nacional.jar*" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -Confirm:$false }
Start-Sleep -Seconds 2

# --- copia os arquivos ----------------------------------------------------
Write-Host "Copiando arquivos para $PastaInstalacao ..."
New-Item -ItemType Directory -Force -Path "$PastaInstalacao\calculadora\db", "$PastaInstalacao\logs" | Out-Null
Copy-Item $Jar "$PastaInstalacao\api-simples-nacional.jar" -Force
Copy-Item $Banco "$PastaInstalacao\calculadora\db\calculadora-pro.db" -Force

# Script de inicialização: o banco é lido de .\calculadora\db, então o diretório de trabalho importa.
$iniciar = @"
@echo off
cd /d "$PastaInstalacao"
"$Java" --enable-native-access=ALL-UNNAMED -Xms256m -Xmx1g -Dspring.profiles.active=offline -Dserver.port=$Porta -jar api-simples-nacional.jar >> "logs\calculadora.log" 2>&1
"@
Set-Content -Path "$PastaInstalacao\iniciar.cmd" -Value $iniciar -Encoding ASCII

# --- tarefa agendada ------------------------------------------------------
Write-Host "Configurando a tarefa agendada '$NomeTarefa' ..."
$acao = New-ScheduledTaskAction -Execute "cmd.exe" -Argument "/c `"$PastaInstalacao\iniciar.cmd`"" -WorkingDirectory $PastaInstalacao
$gatilho = New-ScheduledTaskTrigger -AtStartup
$usuario = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
$config = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) `
    -StartWhenAvailable -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName $NomeTarefa -Action $acao -Trigger $gatilho -Principal $usuario -Settings $config `
    -Description "Calculadora IBS/CBS - Simples Nacional (http://localhost:$Porta/api/)" -Force | Out-Null

# --- firewall: só rede local ---------------------------------------------
$regra = "Calculadora Tributos (TCP $Porta)"
Get-NetFirewallRule -DisplayName $regra -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName $regra -Direction Inbound -Protocol TCP -LocalPort $Porta `
    -RemoteAddress LocalSubnet -Profile Domain, Private -Action Allow | Out-Null

# --- inicia e confere -----------------------------------------------------
Write-Host "Iniciando a calculadora (leva cerca de 30 segundos)..."
Start-ScheduledTask -TaskName $NomeTarefa
$ok = $false
for ($i = 0; $i -lt 90 -and -not $ok; $i++) {
    Start-Sleep -Seconds 2
    try { $ok = (Invoke-WebRequest -UseBasicParsing "http://localhost:$Porta/api/versao" -TimeoutSec 3).StatusCode -eq 200 } catch { }
}

$ips = Get-NetIPAddress -AddressFamily IPv4 |
    Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" } |
    Select-Object -ExpandProperty IPAddress
$perfis = Get-NetConnectionProfile | Select-Object -ExpandProperty NetworkCategory

Write-Host ""
if ($ok) {
    Write-Host "Calculadora instalada e em execução." -ForegroundColor Green
    Write-Host "Endereço para os colaboradores:"
    $ips | ForEach-Object { Write-Host "   http://$($_):$Porta/api/" -ForegroundColor Cyan }
} else {
    Write-Host "A calculadora não respondeu a tempo. Veja o log: $PastaInstalacao\logs\calculadora.log" -ForegroundColor Yellow
}
if ($perfis -contains "Public") {
    Write-Host ""
    Write-Host "ATENÇÃO: a rede deste computador está como 'Pública'. A regra do firewall só vale para redes" -ForegroundColor Yellow
    Write-Host "'Particular' ou 'Domínio'. Altere em Configurações > Rede e Internet > Propriedades da rede." -ForegroundColor Yellow
}
