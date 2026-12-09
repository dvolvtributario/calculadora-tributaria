# Instalação no servidor da empresa

A calculadora fica disponível para os colaboradores pelo navegador, somente na rede interna do escritório:

```
http://IP-DO-SERVIDOR:8082/api/
```

A documentação técnica (Swagger) fica em `http://IP-DO-SERVIDOR:8082/api/swagger-ui/index.html`.

## Como funciona

- **Computador de desenvolvimento:** fica com o código e gera o pacote de instalação.
- **Servidor:** recebe só o pacote pronto (a calculadora, a API do regime regular da Receita, o banco com as regras tributárias e o Java 25). Não precisa de Git, Maven, do código nem de Java instalado.
- **Comparar com outro regime:** a tela calcula o regime regular pela API oficial da Receita (`calculadora-rtc-regime-regular`), que roda no servidor ao lado da calculadora, só para o próprio servidor (`127.0.0.1:8083`). Os colaboradores continuam acessando apenas a porta 8082; a calculadora repassa as chamadas.

| Etapa | Onde | Automático ou manual |
|---|---|---|
| Gerar o pacote | Computador de desenvolvimento | Automático (`empacotar.ps1`) |
| Levar o pacote ao servidor | – | **Manual** (pasta de rede ou pendrive) |
| Instalar e ligar a calculadora | Servidor | Automático (`instalar-servidor.ps1`), rodado **manualmente como Administrador** |
| Rede do Windows como Particular | Servidor | **Manual**, só se o script avisar que está Pública |
| IP fixo para o servidor | Roteador ou responsável pela rede | **Manual**, recomendado |
| Divulgar o endereço aos colaboradores | – | **Manual** |

## 1. Gerar o pacote (computador de desenvolvimento)

O banco precisa estar gerado em `calculadora\db\calculadora-pro.db`. O projeto `calculadora-rtc-regime-regular` (clone do GitHub da Receita) precisa estar na pasta ao lado deste. Em um PowerShell comum, na pasta do projeto:

```powershell
powershell -ExecutionPolicy Bypass -File .\deploy\empacotar.ps1
```

O script gera os JARs e monta `dist\CalculadoraTributos-pacote.zip` (cerca de 370 MB) com:

- `api-simples-nacional.jar`: a calculadora;
- `api-regime-geral.jar`: a API do regime regular da Receita, usada no "Comparar com outro regime";
- `calculadora\db\calculadora-pro.db`: o banco com as regras tributárias;
- `java\`: cópia do Java 25 desta máquina, para o servidor não precisar instalar;
- `instalar-servidor.ps1`: o instalador.

Opções: `-JavaHome "C:\caminho\do\jdk-25"`, `-SemJava` (o pacote vai sem o Java, e o servidor precisa ter o JDK 25 instalado), `-SemCompilar` (usa os JARs já gerados), `-ProjetoRegimeRegular "C:\..."` (se o projeto do regime regular estiver em outra pasta) e `-SemRegimeRegular` (o pacote vai sem ele, e a comparação fica indisponível na tela).

A pasta `dist/` está no `.gitignore`: o pacote não vai para o GitHub.

## 2. Instalar no servidor

1. Copie o `CalculadoraTributos-pacote.zip` para o servidor e descompacte.
2. Abra o terminal como Administrador: clique com o botão direito no menu Iniciar e escolha **Terminal (Administrador)**.
3. Entre na pasta descompactada e rode o instalador:

```powershell
cd "C:\caminho\da\pasta\CalculadoraTributos-pacote"
powershell -ExecutionPolicy Bypass -File .\instalar-servidor.ps1
```

Em cerca de um minuto, o script:

1. Confere o pacote, o Java 25 e se a porta 8082 está livre.
2. Para a versão em execução, se houver, e copia tudo para `C:\CalculadoraTributos`.
3. Cria a tarefa agendada **Calculadora Tributos**, que liga a calculadora junto com o Windows, mesmo sem ninguém logado, e a religa se cair. Cria também a **Calculadora Tributos - Regime Regular**, do mesmo jeito, para a API do regime regular (porta 8083, só para o próprio servidor, sem regra no firewall).
4. Libera a porta 8082 no Firewall **somente para a rede local**.
5. Desativa a suspensão e a hibernação do Windows quando ligado na tomada.
6. Liga a calculadora, espera responder e mostra o endereço, por exemplo `http://192.168.0.10:8082/api/`.

Opções: `-Porta` (padrão 8082), `-PortaRegimeRegular` (padrão 8083), `-PastaInstalacao` (padrão `C:\CalculadoraTributos`), `-MemoriaMaxima` (padrão `1g`), `-JavaHome` (só para pacote sem Java) e `-Desinstalar`.

4. Se o script avisar que a rede está **Pública**, mude para **Particular** em Configurações > Rede e Internet > (sua rede) > Tipo de perfil de rede. A regra do firewall só vale em redes Particular ou Domínio. Não precisa rodar o script de novo.
5. Abra o endereço em outro computador do escritório para confirmar e passe-o para os colaboradores.

**Recomendado:** peça a quem cuida da rede um IP fixo para o servidor (reserva de DHCP no roteador). Sem isso, o IP pode mudar e o endereço da calculadora muda junto. O endereço pelo nome do computador (`http://NOME-DO-SERVIDOR:8082/api/`, também mostrado pelo script) costuma funcionar mesmo que o IP mude.

## Funcionamento contínuo

Depois de instalada, a calculadora fica sempre ligada no servidor:

- **Ao ligar o computador:** ela sobe sozinha, mesmo sem ninguém fazer login, cerca de 30 segundos depois que o Windows inicia.
- **Se ela cair:** o Windows a liga de novo em 1 minuto.
- **Se o computador reiniciar** (atualização do Windows, queda de energia): ela volta sozinha quando o computador ligar.
- **Suspensão:** desativada pelo script, para a calculadora não sair do ar com o servidor parado.

O único caso em que ela fica fora do ar é com o **servidor desligado**: ela não volta enquanto alguém não ligar o computador. Combine de deixar o servidor sempre ligado. Se quiser que ele ligue sozinho depois de uma queda de energia, ative "ligar após perda de energia" (Restore on AC Power Loss) na BIOS.

## Operação do dia a dia

Comandos no **Terminal (Administrador)** do servidor:

| Ação | Comando |
|---|---|
| Ver se está no ar | `Invoke-WebRequest -UseBasicParsing http://localhost:8082/api/versao` (deve responder `StatusCode 200`) |
| Ver se a comparação está no ar | `Invoke-WebRequest -UseBasicParsing http://localhost:8082/api/calculadora/regime-regular/ufs` (deve responder `StatusCode 200`) |
| Parar | `Stop-ScheduledTask "Calculadora Tributos"; Stop-ScheduledTask "Calculadora Tributos - Regime Regular"; Get-CimInstance Win32_Process -Filter "Name='java.exe'" \| ? { $_.CommandLine -like '*api-simples-nacional.jar*' -or $_.CommandLine -like '*api-regime-geral.jar*' } \| % { Stop-Process $_.ProcessId -Force }` |
| Ligar | `Start-ScheduledTask "Calculadora Tributos - Regime Regular"; Start-ScheduledTask "Calculadora Tributos"` |
| Ver o log | `Get-Content C:\CalculadoraTributos\logs\calculadora.log -Tail 50` (regime regular: `logs\regime-regular.log`) |
| Desinstalar | `powershell -ExecutionPolicy Bypass -File .\instalar-servidor.ps1 -Desinstalar` (na pasta do pacote) |

Os logs crescem com o tempo. Se ficarem grandes, pare a calculadora, apague os arquivos de `C:\CalculadoraTributos\logs\` e ligue de novo.

## Atualizar

### Código novo (tela, correções)

1. No computador de desenvolvimento, com o código atualizado, gere um pacote novo (passo 1).
2. Leve o zip novo ao servidor, descompacte e rode o `instalar-servidor.ps1` de novo (passo 2). Ele para a versão antiga e coloca a nova no lugar.

### Regras tributárias (banco)

Quando a Receita publicar novos scripts:

1. Baixe a pasta `flyway/` mais recente de https://github.com/ReceitaFederal/calculadora-rtc-regime-regular e substitua a do projeto.
2. Gere o banco: `.\mvnw.cmd flyway:migrate "-Dflyway.configFiles=flyway\flyway-pro.conf" --batch-mode --errors`
3. Gere um pacote novo e instale-o no servidor. As duas APIs usam o mesmo banco.

### API do regime regular

Quando a Receita publicar uma versão nova do `calculadora-rtc-regime-regular`, atualize o clone (`git pull` ou o checkout da release) e gere um pacote novo: o `empacotar.ps1` gera o JAR dele também.

Para saber se o banco está desatualizado, acesse `http://IP-DO-SERVIDOR:8082/api/versao/status`. O rodapé da tela também mostra a versão do banco em uso.

## Problemas comuns

| Sintoma | O que fazer |
|---|---|
| "Abra o PowerShell como Administrador" | Feche o terminal e abra pelo menu Iniciar > botão direito > **Terminal (Administrador)**. |
| "A porta 8082 já está em uso" | Outro programa usa a porta. Rode o instalador com `-Porta 8083` (ou outra) e divulgue o endereço com essa porta. |
| Abre no servidor (`localhost`) mas não nos outros computadores | Rede como Pública (mude para Particular), IP errado ou outro firewall/antivírus bloqueando a porta. |
| "A calculadora não respondeu a tempo" | Veja o log (`C:\CalculadoraTributos\logs\calculadora.log`), procurando por `ERROR` ou `APPLICATION FAILED`. |
| O endereço parou de funcionar depois de um tempo | O IP do servidor mudou. Use o endereço pelo nome do computador ou fixe o IP. |
| "Regime regular indisponível" ao comparar | A API do regime regular não está no ar. Veja `C:\CalculadoraTributos\logs\regime-regular.log` e ligue a tarefa **Calculadora Tributos - Regime Regular**. O cálculo do Simples continua funcionando. |
| Tela sem as fontes da Greentax | O servidor ou o computador do colaborador está sem internet. A tela usa a fonte padrão do Windows e o cálculo funciona normalmente. |

## Personalizações feitas neste projeto

- `src/main/resources/static/index.html`: tela da calculadora para os colaboradores.
- `ClassificacaoSimplesController`: endpoint `GET /calculadora/simples-nacional/classificacoes?data=&tpDoc=`, que alimenta a lista de cClassTrib da tela.
- `application-offline.yml`: `springdoc.swagger-ui.use-root-path: false`, para que `/api/` abra a tela e não o Swagger.
- `RegimeRegularController`: repasse `calculadora/regime-regular/*` para a API do regime regular (`regime-regular.url` no `application-offline.yml`), usado pelo "Comparar com outro regime".
- `deploy/empacotar.ps1` e `deploy/instalar-servidor.ps1`: geração do pacote e instalação no servidor.

Ao incorporar uma versão nova da calculadora da Receita, preserve esses pontos.

Os testes automáticos precisam de `-Dapplication.db.download.url=`, porque o perfil de testes do projeto original não define essa propriedade. Cada versão nova da calculadora pode exigir scripts Flyway mais novos: se muitos testes falharem com `no such table` ou `no such column`, atualize a pasta `flyway/` e gere o banco de novo. A versão 1.0.2 foi validada com o banco V0073 (380 testes passando).
