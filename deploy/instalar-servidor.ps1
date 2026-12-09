<#
  Instala, atualiza ou desinstala a Calculadora IBS/CBS (Simples Nacional) no servidor da empresa.
  Roda DENTRO do pacote gerado pelo deploy\empacotar.ps1 (no computador de desenvolvimento):
  o servidor não precisa de Git, Maven nem do código.

  O que faz:
    1. Confere o PowerShell (Administrador), o pacote, o Java 25 e a porta
    2. Para a versão em execução e copia o JAR, o banco e o Java para a pasta de instalação
    3. Cria a tarefa agendada "Calculadora Tributos", que sobe a calculadora junto com
       o Windows (mesmo sem ninguém logado) e a reinicia se cair. Se o pacote trouxer a API do
       regime regular (api-regime-geral.jar), cria também a tarefa "Calculadora Tributos - Regime Regular",
       que a sobe só para este computador (127.0.0.1, porta -PortaRegimeRegular), sem abrir no firewall
    4. Libera a porta no Firewall somente para a rede local
    5. Desativa a suspensão e a hibernação quando ligado na tomada
    6. Inicia a calculadora, espera responder e mostra o endereço para os colaboradores

  Como usar (PowerShell COMO ADMINISTRADOR, no servidor, na pasta do pacote descompactado):
    powershell -ExecutionPolicy Bypass -File .\instalar-servidor.ps1
  Opções:
    -Porta 8082                          porta HTTP (padrão 8082)
    -PortaRegimeRegular 8083             porta interna da API do regime regular (padrão 8083)
    -PastaInstalacao "C:\CalculadoraTributos"
    -MemoriaMaxima "1g"                  memória máxima da JVM
    -JavaHome "C:\caminho\do\jdk-25"    só se o pacote veio sem o Java
    -Desinstalar                         para a calculadora, remove a tarefa e a regra do firewall
  Para atualizar: gere um pacote novo, copie para o servidor e rode o script de novo.
#>
param(
    [string]$PastaInstalacao = "C:\CalculadoraTributos",
    [int]$Porta = 8082,
    [int]$PortaRegimeRegular = 8083,
    [string]$MemoriaMaxima = "1g",
    [string]$JavaHome = "",
    [switch]$Desinstalar
)

$ErrorActionPreference = "Stop"
$NomeTarefa = "Calculadora Tributos"
$RegraFirewall = "Calculadora Tributos (TCP $Porta)"
$Pacote = $PSScriptRoot
$NomeJar = "api-simples-nacional.jar"
$NomeTarefaRegular = "Calculadora Tributos - Regime Regular"
$NomeJarRegular = "api-regime-geral.jar"

function Write-Etapa([string]$texto) { Write-Host ""; Write-Host "==> $texto" -ForegroundColor Cyan }

function Stop-Calculadora {
    foreach ($t in $NomeTarefa, $NomeTarefaRegular) {
        if (Get-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue) {
            Stop-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue
        }
    }
    # A tarefa roda cmd.exe -> java.exe; parar a tarefa nem sempre encerra o java.
    Get-CimInstance Win32_Process -Filter "Name='java.exe'" |
        Where-Object { ($_.CommandLine -like "*$NomeJar*" -or $_.CommandLine -like "*$NomeJarRegular*") -and
                       $_.CommandLine -like "*spring.profiles.active=offline*" } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -Confirm:$false }
    Start-Sleep -Seconds 2
}

function Test-Java25([string]$pasta) {
    if (-not $pasta -or -not (Test-Path (Join-Path $pasta "bin\java.exe"))) { return $false }
    $linha = Select-String -Path (Join-Path $pasta "release") -Pattern '^JAVA_VERSION=' -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty Line
    return ($linha -match '"25(\.|")')
}

# --- administrador --------------------------------------------------------
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { throw "Abra o PowerShell como Administrador e rode o script de novo." }

# --- desinstalar ----------------------------------------------------------
if ($Desinstalar) {
    Write-Etapa "Desinstalando"
    Stop-Calculadora
    Unregister-ScheduledTask -TaskName $NomeTarefa -Confirm:$false -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $NomeTarefaRegular -Confirm:$false -ErrorAction SilentlyContinue
    Get-NetFirewallRule -DisplayName "Calculadora Tributos (TCP *)" -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    Write-Host "Tarefa e regra do firewall removidas. A pasta $PastaInstalacao foi mantida (apague-a se quiser)." -ForegroundColor Green
    return
}

# --- pacote ---------------------------------------------------------------
Write-Etapa "Conferindo o pacote"
$Jar = Join-Path $Pacote $NomeJar
$Banco = Join-Path $Pacote "calculadora\db\calculadora-pro.db"
if (-not (Test-Path $Jar)) { throw "Não achei $NomeJar ao lado do script. Rode o script de dentro da pasta do pacote." }
if (-not (Test-Path $Banco)) { throw "Não achei calculadora\db\calculadora-pro.db no pacote." }
$JarRegular = Join-Path $Pacote $NomeJarRegular
$ComRegimeRegular = Test-Path $JarRegular
if (-not $ComRegimeRegular) {
    Write-Host "O pacote veio sem ${NomeJarRegular}: o 'Comparar com outro regime' da tela ficará indisponível." -ForegroundColor Yellow
}

# Java: o do pacote; senão -JavaHome; senão um JDK 25 instalado.
$JavaPacote = Join-Path $Pacote "java"
$UsarJavaDoPacote = Test-Java25 $JavaPacote
if (-not $UsarJavaDoPacote) {
    if (-not (Test-Java25 $JavaHome)) {
        $JavaHome = Get-ChildItem "C:\Program Files\Microsoft", "C:\Program Files\Eclipse Adoptium", "C:\Program Files\Java" `
            -Directory -Filter "jdk-25*" -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
    }
    if (-not (Test-Java25 $JavaHome)) {
        throw "O pacote veio sem o Java e não achei o JDK 25 instalado. Gere o pacote com o Java ou informe -JavaHome."
    }
    $Java = Join-Path $JavaHome "bin\java.exe"
} else {
    $Java = Join-Path $PastaInstalacao "java\bin\java.exe"
}

# --- porta livre (ou ocupada pela própria calculadora) ------------------
$ocupada = Get-NetTCPConnection -LocalPort $Porta -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
if ($ocupada) {
    $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$($ocupada.OwningProcess)"
    if ($proc.CommandLine -notlike "*$NomeJar*") {
        throw "A porta $Porta já está em uso por outro programa ($($proc.Name), PID $($proc.ProcessId)). Use -Porta com outra porta."
    }
}
if ($ComRegimeRegular) {
    $ocupada = Get-NetTCPConnection -LocalPort $PortaRegimeRegular -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($ocupada) {
        $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$($ocupada.OwningProcess)"
        if ($proc.CommandLine -notlike "*$NomeJarRegular*") {
            throw "A porta $PortaRegimeRegular já está em uso por outro programa ($($proc.Name), PID $($proc.ProcessId)). Use -PortaRegimeRegular com outra porta."
        }
    }
}

# --- para a versão em execução e copia ----------------------------------
Write-Etapa "Copiando para $PastaInstalacao"
Stop-Calculadora
New-Item -ItemType Directory -Force -Path "$PastaInstalacao\calculadora\db", "$PastaInstalacao\logs" | Out-Null
Copy-Item $Jar "$PastaInstalacao\$NomeJar" -Force
Copy-Item $Banco "$PastaInstalacao\calculadora\db\calculadora-pro.db" -Force
if ($ComRegimeRegular) { Copy-Item $JarRegular "$PastaInstalacao\$NomeJarRegular" -Force }
if ($UsarJavaDoPacote) {
    if (Test-Path "$PastaInstalacao\java") { Remove-Item "$PastaInstalacao\java" -Recurse -Force }
    Copy-Item $JavaPacote "$PastaInstalacao\java" -Recurse
}

# O banco é lido de .\calculadora\db: o diretório de trabalho importa. As duas APIs usam o mesmo banco.
$iniciar = @"
@echo off
cd /d "$PastaInstalacao"
"$Java" --enable-native-access=ALL-UNNAMED -Xms256m -Xmx$MemoriaMaxima -Dspring.profiles.active=offline -Dserver.port=$Porta -Dregime-regular.url=http://127.0.0.1:$PortaRegimeRegular/api -jar $NomeJar >> "logs\calculadora.log" 2>&1
"@
Set-Content -Path "$PastaInstalacao\iniciar.cmd" -Value $iniciar -Encoding ASCII
# API do regime regular: só para este computador (127.0.0.1); a tela fala com ela pela calculadora.
$iniciarRegular = @"
@echo off
cd /d "$PastaInstalacao"
"$Java" --enable-native-access=ALL-UNNAMED -Xms256m -Xmx768m -Dspring.profiles.active=offline -Dserver.address=127.0.0.1 -Dserver.port=$PortaRegimeRegular -Dmanagement.server.port=-1 -jar $NomeJarRegular >> "logs\regime-regular.log" 2>&1
"@
if ($ComRegimeRegular) { Set-Content -Path "$PastaInstalacao\iniciar-regime-regular.cmd" -Value $iniciarRegular -Encoding ASCII }

# --- tarefa agendada ------------------------------------------------------
Write-Etapa "Configurando a tarefa agendada '$NomeTarefa'"
$acao = New-ScheduledTaskAction -Execute "cmd.exe" -Argument "/c `"$PastaInstalacao\iniciar.cmd`"" -WorkingDirectory $PastaInstalacao
$gatilho = New-ScheduledTaskTrigger -AtStartup
$usuario = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
$config = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) `
    -StartWhenAvailable -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName $NomeTarefa -Action $acao -Trigger $gatilho -Principal $usuario -Settings $config `
    -Description "Calculadora IBS/CBS - Simples Nacional (http://localhost:$Porta/api/)" -Force | Out-Null
if ($ComRegimeRegular) {
    $acaoRegular = New-ScheduledTaskAction -Execute "cmd.exe" -Argument "/c `"$PastaInstalacao\iniciar-regime-regular.cmd`"" -WorkingDirectory $PastaInstalacao
    Register-ScheduledTask -TaskName $NomeTarefaRegular -Action $acaoRegular -Trigger $gatilho -Principal $usuario -Settings $config `
        -Description "API do regime regular da Receita, usada pela Calculadora Tributos (http://127.0.0.1:$PortaRegimeRegular/api/)" -Force | Out-Null
} else {
    Unregister-ScheduledTask -TaskName $NomeTarefaRegular -Confirm:$false -ErrorAction SilentlyContinue
}

# --- firewall: só rede local ---------------------------------------------
Write-Etapa "Liberando a porta $Porta no firewall (somente rede local)"
Get-NetFirewallRule -DisplayName "Calculadora Tributos (TCP *)" -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName $RegraFirewall -Direction Inbound -Protocol TCP -LocalPort $Porta `
    -RemoteAddress LocalSubnet -Profile Domain, Private -Action Allow | Out-Null

# --- energia: sem suspensão na tomada -----------------------------------
# Em Windows 10/11 de mesa, a suspensão tira a calculadora do ar para todos.
Write-Etapa "Desativando a suspensão e a hibernação quando ligado na tomada"
powercfg /change standby-timeout-ac 0
powercfg /change hibernate-timeout-ac 0

# --- inicia e confere -----------------------------------------------------
Write-Etapa "Iniciando a calculadora (cerca de 30 segundos)"
if ($ComRegimeRegular) { Start-ScheduledTask -TaskName $NomeTarefaRegular }
Start-ScheduledTask -TaskName $NomeTarefa
$ok = $false
for ($i = 0; $i -lt 90 -and -not $ok; $i++) {
    Start-Sleep -Seconds 2
    try { $ok = (Invoke-WebRequest -UseBasicParsing "http://localhost:$Porta/api/versao" -TimeoutSec 3).StatusCode -eq 200 } catch { }
}
$okRegular = -not $ComRegimeRegular
for ($i = 0; $i -lt 30 -and -not $okRegular; $i++) {
    try { $okRegular = (Invoke-WebRequest -UseBasicParsing "http://localhost:$Porta/api/calculadora/regime-regular/ufs" -TimeoutSec 3).StatusCode -eq 200 } catch { }
    if (-not $okRegular) { Start-Sleep -Seconds 2 }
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
    Write-Host "   http://$($env:COMPUTERNAME):$Porta/api/" -ForegroundColor Cyan
} else {
    Write-Host "A calculadora não respondeu a tempo. Veja o log: $PastaInstalacao\logs\calculadora.log" -ForegroundColor Yellow
}
if ($ComRegimeRegular -and -not $okRegular) {
    Write-Host "A API do regime regular não respondeu a tempo. Veja o log: $PastaInstalacao\logs\regime-regular.log" -ForegroundColor Yellow
}
if ($perfis -contains "Public") {
    Write-Host ""
    Write-Host "ATENÇÃO: a rede deste computador está como 'Pública'. A regra do firewall só vale para redes" -ForegroundColor Yellow
    Write-Host "'Particular' ou 'Domínio'. Altere em Configurações > Rede e Internet > Propriedades da rede." -ForegroundColor Yellow
}
