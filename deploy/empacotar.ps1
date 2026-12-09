<#
  Monta o pacote de instalação da Calculadora IBS/CBS (Simples Nacional) para o servidor.
  Roda no computador de desenvolvimento; o servidor só recebe o pacote pronto.

  O pacote (pasta dist\CalculadoraTributos-pacote, mais um .zip dela) leva:
    api-simples-nacional.jar          a calculadora (Simples Nacional e a tela)
    api-regime-geral.jar              a API do regime regular da Receita, usada no "Comparar com outro regime"
    calculadora\db\calculadora-pro.db o banco com as regras tributárias
    java\                             o Java 25 (cópia do JDK desta máquina), para o servidor não precisar instalar
    instalar-servidor.ps1             o instalador, que roda no servidor

  Como usar (PowerShell comum, na pasta do projeto):
    powershell -ExecutionPolicy Bypass -File .\deploy\empacotar.ps1
  Opções:
    -JavaHome "C:\caminho\do\jdk-25"   se o Java 25 não for encontrado sozinho
    -SemJava                           não leva o Java (o servidor precisa ter o JDK 25 instalado)
    -SemCompilar                       usa os JARs já gerados (target\ de cada projeto)
    -ProjetoRegimeRegular "C:\..."     pasta do calculadora-rtc-regime-regular (padrão: ao lado deste projeto)
    -SemRegimeRegular                  não leva a API do regime regular (a comparação fica indisponível)
#>
param(
    [string]$JavaHome = $env:JAVA_HOME,
    [switch]$SemJava,
    [switch]$SemCompilar,
    [string]$ProjetoRegimeRegular = "",
    [switch]$SemRegimeRegular
)

$ErrorActionPreference = "Stop"
$Projeto = Split-Path -Parent $PSScriptRoot
$NomeJar = "api-simples-nacional.jar"
$NomeJarRegular = "api-regime-geral.jar"
if (-not $ProjetoRegimeRegular) { $ProjetoRegimeRegular = Join-Path (Split-Path -Parent $Projeto) "calculadora-rtc-regime-regular" }
$Saida = Join-Path $Projeto "dist\CalculadoraTributos-pacote"

function Write-Etapa([string]$texto) { Write-Host ""; Write-Host "==> $texto" -ForegroundColor Cyan }

# --- Java 25 --------------------------------------------------------------
if (-not $JavaHome -or -not (Test-Path (Join-Path $JavaHome "bin\java.exe"))) {
    $JavaHome = Get-ChildItem "C:\Program Files\Microsoft", "C:\Program Files\Eclipse Adoptium", "C:\Program Files\Java" `
        -Directory -Filter "jdk-25*" -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $JavaHome -or -not (Test-Path (Join-Path $JavaHome "bin\java.exe"))) {
    throw "Java 25 não encontrado. Informe -JavaHome 'C:\caminho\do\jdk-25'."
}
$versaoJava = Select-String -Path (Join-Path $JavaHome "release") -Pattern '^JAVA_VERSION=' -ErrorAction SilentlyContinue |
    Select-Object -First 1 -ExpandProperty Line
if ($versaoJava -notmatch '"25(\.|")') { throw "O Java em $JavaHome não é o 25 ($versaoJava)." }
$env:JAVA_HOME = $JavaHome.TrimEnd('\')

# --- JAR e banco ----------------------------------------------------------
Push-Location $Projeto
try {
    if (-not $SemCompilar) {
        Write-Etapa "Gerando o JAR"
        & .\mvnw.cmd -q package -DskipTests
        if ($LASTEXITCODE -ne 0) { throw "Falha ao gerar o JAR (mvnw package)." }
    }
} finally {
    Pop-Location
}
# --- API do regime regular (projeto da Receita, ao lado deste) ----------
$JarRegular = Join-Path $ProjetoRegimeRegular "target\$NomeJarRegular"
if (-not $SemRegimeRegular) {
    if (-not (Test-Path (Join-Path $ProjetoRegimeRegular "pom.xml"))) {
        throw "Projeto do regime regular não encontrado em $ProjetoRegimeRegular. Informe -ProjetoRegimeRegular ou use -SemRegimeRegular."
    }
    if (-not $SemCompilar) {
        Write-Etapa "Gerando o JAR da API do regime regular"
        Push-Location $ProjetoRegimeRegular
        try {
            & .\mvnw.cmd -q package -DskipTests
            if ($LASTEXITCODE -ne 0) { throw "Falha ao gerar o JAR do regime regular (mvnw package)." }
        } finally {
            Pop-Location
        }
    }
    if (-not (Test-Path $JarRegular)) { throw "JAR do regime regular não encontrado em $JarRegular. Rode sem -SemCompilar." }
}

$Jar = Join-Path $Projeto "target\$NomeJar"
$Banco = Join-Path $Projeto "calculadora\db\calculadora-pro.db"
if (-not (Test-Path $Jar)) { throw "JAR não encontrado em $Jar. Rode sem -SemCompilar." }
if (-not (Test-Path $Banco)) { throw "Banco não encontrado em $Banco. Gere-o com o flyway:migrate (ver deploy\LEIA-ME.md)." }

# --- monta o pacote -------------------------------------------------------
Write-Etapa "Montando o pacote em $Saida"
if (Test-Path $Saida) { Remove-Item $Saida -Recurse -Force }
New-Item -ItemType Directory -Force -Path "$Saida\calculadora\db" | Out-Null
Copy-Item $Jar "$Saida\$NomeJar"
if (-not $SemRegimeRegular) { Copy-Item $JarRegular "$Saida\$NomeJarRegular" }
Copy-Item $Banco "$Saida\calculadora\db\calculadora-pro.db"
Copy-Item (Join-Path $PSScriptRoot "instalar-servidor.ps1") "$Saida\instalar-servidor.ps1"
Copy-Item (Join-Path $PSScriptRoot "LEIA-ME.md") "$Saida\LEIA-ME.md"
if (-not $SemJava) {
    Write-Host "Copiando o Java 25 de $JavaHome ..."
    Copy-Item $JavaHome "$Saida\java" -Recurse
}

$zip = "$Saida.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Write-Etapa "Compactando em $zip"
Compress-Archive -Path "$Saida\*" -DestinationPath $zip

$tamanho = "{0:N0} MB" -f ((Get-Item $zip).Length / 1MB)
Write-Host ""
Write-Host "Pacote pronto: $zip ($tamanho)" -ForegroundColor Green
Write-Host "No servidor: descompacte, abra o PowerShell como Administrador na pasta e rode"
Write-Host "   powershell -ExecutionPolicy Bypass -File .\instalar-servidor.ps1" -ForegroundColor Cyan
