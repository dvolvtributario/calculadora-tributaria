# Instalação no servidor da empresa

A calculadora fica disponível para os colaboradores pelo navegador, somente na rede interna:

```
http://IP-DO-SERVIDOR:8082/api/
```

A documentação técnica (Swagger) continua em `http://IP-DO-SERVIDOR:8082/api/swagger-ui/index.html`.

## Pré-requisitos no servidor

- **JDK 25** instalado (ex.: Microsoft Build of OpenJDK 25 ou Eclipse Temurin 25). A partir da versão 1.0.2 da calculadora, o Java 21 não serve mais.
- Esta pasta do projeto copiada para o servidor, **com o banco já gerado** em `calculadora\db\calculadora-pro.db`.
- A rede do Windows configurada como **Particular** (ou Domínio), não Pública.

## Instalar (ou atualizar)

Em um PowerShell **aberto como Administrador**, dentro da pasta do projeto:

```powershell
$env:JAVA_HOME = "C:\Program Files\Microsoft\jdk-25.0.5.102-hotspot"   # ajuste se o caminho for outro
.\mvnw.cmd package -DskipTests
powershell -ExecutionPolicy Bypass -File .\deploy\instalar-servidor.ps1
```

O script:

1. Copia o JAR e o banco para `C:\CalculadoraTributos`.
2. Cria a tarefa agendada **Calculadora Tributos**, que inicia junto com o Windows, mesmo sem ninguém logado, e reinicia se cair.
3. Libera a porta 8082 no Firewall **somente para a rede local**.
4. Inicia a calculadora e mostra o endereço para os colaboradores.

Rodar o script de novo atualiza a instalação.

## Atualizar as regras tributárias (banco)

Quando a Receita publicar novos scripts:

1. Baixe a pasta `flyway/` mais recente de https://github.com/ReceitaFederal/calculadora-rtc-regime-regular e substitua a do projeto.
2. Gere o banco: `.\mvnw.cmd flyway:migrate "-Dflyway.configFiles=flyway\flyway-pro.conf" --batch-mode --errors`
3. Rode de novo o `instalar-servidor.ps1`.

Para saber se o banco está desatualizado, acesse `http://IP-DO-SERVIDOR:8082/api/versao/status`.

## Operação do dia a dia

| Ação | Comando (PowerShell como Administrador) |
|---|---|
| Parar | `Stop-ScheduledTask "Calculadora Tributos"; Get-CimInstance Win32_Process -Filter "Name='java.exe'" \| ? CommandLine -like '*CalculadoraTributos*' \| % { Stop-Process $_.ProcessId -Force }` |
| Iniciar | `Start-ScheduledTask "Calculadora Tributos"` |
| Ver o log | `Get-Content C:\CalculadoraTributos\logs\calculadora.log -Tail 50` |
| Desinstalar | `Unregister-ScheduledTask "Calculadora Tributos" -Confirm:$false; Remove-NetFirewallRule -DisplayName "Calculadora Tributos (TCP 8082)"` |

O log cresce com o tempo. Se ficar grande, pare a calculadora, apague `logs\calculadora.log` e inicie de novo.

## Personalizações feitas neste projeto

- `src/main/resources/static/index.html`: tela da calculadora para os colaboradores.
- `ClassificacaoSimplesController`: endpoint `GET /calculadora/simples-nacional/classificacoes?data=&tpDoc=`, que alimenta a lista de cClassTrib da tela.
- `application-offline.yml`: `springdoc.swagger-ui.use-root-path: false`, para que `/api/` abra a tela e não o Swagger.

Ao incorporar uma versão nova da calculadora da Receita, preserve esses três pontos.

Os testes automáticos precisam de `-Dapplication.db.download.url=`, porque o perfil de testes do projeto original não define essa propriedade. Cada versão nova da calculadora pode exigir scripts Flyway mais novos: se muitos testes falharem com `no such table` ou `no such column`, atualize a pasta `flyway/` e gere o banco de novo. A versão 1.0.2 foi validada com o banco V0073 (380 testes passando).
