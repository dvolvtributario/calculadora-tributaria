# Changelog

Todas as mudanças notáveis neste projeto serão documentadas neste arquivo.

O formato é baseado em [Mantenha um Changelog](https://keepachangelog.com/pt-BR/1.1.0/),
e este projeto adere ao [Versionamento Semântico](https://semver.org/lang/pt-BR/).

## [Não publicado]

### Modificado

- Tela: o regime do emitente passa a ser informado pelo "Enquadramento" (Simples Nacional, opção
  pendente, MEI ou regime regular) e pelas caixas "Ultrapassou o sublimite" e "Optou por apurar o
  IBS e a CBS pelo regime regular", nos moldes do simulador oficial. A tela monta o CRT e o
  `tpRegimeIBSCBS` (NF-e, NFC-e) ou o `opSimpNac` e o `regApIBSCBSSN` (NFS-e) e os mostra no painel
  "Campos do documento". Saem os seletores de CRT, `opSimpNac` e `regApIBSCBSSN`.
- Tela: NF-e e NFC-e de quem optou pelo regime regular (CRT 1 ou 2 + `tpRegimeIBSCBS` 1) usam o
  endpoint não assistido, que devolve só a receita bruta. O endpoint clássico recusa esse caso
  (VSN-019).
- Tela: com MEI ou regime regular, o botão "Calcular" fica desativado e a tela explica que a
  operação está fora do escopo do cálculo.
- Tela: as alíquotas do Simples passam a ser informadas uma vez por operação, no bloco "Alíquotas do
  Simples (Anexos)": fonte (1ª faixa da Resolução CGSN 190/2026 ou alíquotas da empresa), uma linha
  por Anexo (I a V, com o par sem redistribuição do ISS dos Anexos III a V na NFS-e) e o fator "r"
  da operação. Cada item usa a linha do Anexo da sua atividade e mostra as alíquotas usadas. Saem
  dos itens o seletor de alíquotas, os campos de IBS e CBS, o par sem redistribuição e o fator "r".
  O que vai para a API não muda: na NF-e/NFC-e a alíquota segue em cada item; na NFS-e, em
  `aliquotasEfetivas`.
- Importação de XML: as alíquotas da nota vão para a linha do Anexo de cada item. Itens do mesmo
  Anexo com alíquotas diferentes ficam com as do primeiro, com aviso.
- Tela: botão "Detalhar base de cálculo" em cada item, nos moldes do simulador oficial. A janela traz
  os campos da nota (NF-e/NFC-e: vProd, vFrete, vSeg, vOutro, vII, vIS, vDesc, PIS, COFINS, ICMS,
  DIFAL, FCP, FCP UF destino e ICMS monofásico; NFS-e: vServ, desconto incondicional e ajustes do
  profissional parceiro), marca a que base cada um pertence (Regular, IS, RBSN) e soma as bases. Com
  o detalhamento confirmado, a base do item é a RBSN derivada e fica travada; as bases Regular e do
  IS são só informativas. O que vai para a API não muda (`baseCalculo`).
- Importação de XML: os valores da nota preenchem o detalhamento da base de cada item.
- Tela: visual refeito com a estrutura do design do Oracle (getdesign.md) e as cores da Greentax:
  superfícies em degraus no lugar de sombras e filetes de destaque, faixa de abertura com título em
  serifa, raios de 4px (botões), 6px (campos) e 8px (cartões), fonte Inter com a
  hierarquia pelo peso e sem espaçamento extra entre letras. Uma só cor de ação (verde Greentax). O
  comportamento da tela e o que vai para a API não mudam.

### Corrigido

- Tela: a opção "3 - Regime Normal, apuração IBS/CBS por fora" enviava CRT 3 + `tpRegimeIBSCBS` 2,
  que é a opção pelo Simples pendente. Agora ela aparece com esse nome.
- Importação de XML: o `tpRegimeIBSCBS` da NF-e/NFC-e passa a ser lido. Antes, nota de regime
  normal (CRT 3 sem `tpRegimeIBSCBS`) era calculada como pendente, e nota de optante pelo regime
  regular (CRT 1 + `tpRegimeIBSCBS` 1) era calculada com IBS e CBS do Simples.
- NFS-e com excesso de sublimite: a linha de alíquotas passa a levar `impedimentoSublimite`, e a
  API deixa de avisar que o regime diverge dela.

## [1.0.2] - 2026-11-18

### Modificado

- `ArredondamentoUtils` passa a ser a cópia única da política numérica da Calculadora, idêntica
  byte a byte à da `api-regime-geral`. O texto da classe deixou de tratar a política como própria
  do Simples Nacional, e a classe ganhou `arredondarAliquotaPublicada` (alíquota com 4 casas) e
  `ratearValorFiscal` (parcelas que somam o total), usados pelo regime geral. Os valores
  calculados pelo Simples Nacional não mudaram.
- ADR003 reescrita: registra a conta interna exata, o arredondamento único de cada valor no
  cálculo do item e as somas sobre os valores publicados, em lugar da precisão interna de 8
  casas.

### Adicionado

- Teste `Teste_ArredondamentoUtilsCopiaUnica`: confere o SHA-256 da classe e do teste dela contra
  constantes iguais nos dois projetos. Alterar `ArredondamentoUtils` exige alterar a cópia da
  `api-regime-geral` e a constante.
- Teste `Teste_ArquiteturaArredondamento`: falha se houver `setScale(`, `RoundingMode` ou
  `MathContext` no código de produção fora de `ArredondamentoUtils`, ou `setRoundingMode` com
  modo que não seja o `MODO` da classe.

## [1.0.1] - 2026-11-18

### Segurança

- Mitigada vulnerabilidade do OpenJDK com `-XX:-UseBASE64Intrinsics`, conforme [aviso de segurança de 17/11/2026](https://openjdk.org/groups/vulnerability/advisories/2026-11-17).

## [1.0.0] - 2026-11-16

### Adicionado

- Os três endpoints de cálculo: campo `motivoEstado` (`codigo`, `descricao`) no item, presente só
  no estado `NAO_CALCULADO` — `REGIME_SOMENTE_RECEITA`, `CATIVSN_AUSENTE`, `CATIVSN_DESCONHECIDO`,
  `CATIVSN_INADMISSIVEL_NO_DOCUMENTO` e `ANEXO_SEM_ALIQUOTA_CBS` (este só no assistido). Os valores
  de `estadoItem` não mudaram.

### Modificado

- Alíquotas do PGDAS com várias linhas para o mesmo CNPJ e período (reprocessamentos, repetições
  da mesma mensagem): duas ou mais linhas não geram mais HTTP 503. A API devolve uma versão, a
  vigente: maior `DTHR_PROCESSAMENTO` (momento em que o PGDAS calculou); desempate maior `NSU`
  (ordem de chegada na RTC); depois maior `DTHR_INCLUSAO` (gravação no banco) e maior `NR_SQ`. A
  mesma linha no `GET` de alíquotas e no cálculo assistido; as demais ficam só na tabela. O
  contrato dos dois endpoints não ganhou campo.
- `dataHoraProcessamento` (`GET` de alíquotas e `resolucaoAliquotas` do assistido): passa a ser o
  instante gravado na coluna `TIMESTAMP WITH TIME ZONE`, em UTC. Antes o deslocamento da coluna
  era descartado e a hora local virava UTC: com a JVM em `America/Sao_Paulo`, a resposta saía três
  horas antes do instante real (ex.: `2026-10-07T11:20:31.47Z` em vez de `14:20:31.47Z`).
- Alíquotas do PGDAS: HTTP 503 só para falha de acesso ao banco (conexão, rede, tempo esgotado,
  recurso indisponível); outra falha da consulta passa a responder HTTP 500 (erro do sistema),
  com o detalhe só no log.
- tpDoc sem tratamento na Calculadora (VSN-015) passa a ser lido da coluna
  `TIPO_DFE.TPDF_B_POSSUI_TRATAMENTO_CALCULADORA`, vigente na data do fato gerador (hoje 77, 94,
  95 e 96, como antes); a mensagem não mudou.

- Plataforma atualizada para corrigir vulnerabilidades identificadas no Dependency-Track:
  Java 21 → **Java 25** e Spring Boot 3.5.16 → **4.1.2** (Spring Framework 7,
  Tomcat 11, Hibernate 7.4, Jackson 3, springdoc-openapi 3.2.0, JaCoCo 0.8.16). O contrato JSON
  dos endpoints foi preservado na migração da plataforma: o Jackson 3 roda com
  `spring.jackson.use-jackson2-defaults: true` e o `type` `about:blank` dos erros, que o Spring
  Framework 7 deixou de preencher, continua no corpo.
- Configuração renomeada pelo Spring Boot 4 (`application.yml`, `application-offline.yml` e
  `application-testes.yml`): opções de data do Jackson em `spring.jackson.datatype.datetime`;
  envio de traces em `management.opentelemetry.tracing.export.otlp.*`; desligamento do envio em
  `management.tracing.export.enabled`.
- Documento OpenAPI (só documentação): propriedades anuláveis passam a `type: [<tipo>, "null"]`,
  exemplos de campos de texto saem como texto e listas ganham descrição e tipo dos itens.
- Novo ADR013 para a migração de plataforma, substituindo o ADR005 sem alterar seu registro
  original de adoção de Spring Boot 3 e Java 21. ADRs de erros, documentação OpenAPI e métricas
  alinhados à migração.

### Removido

- Conjuntos chumbados de tpDoc sem tratamento: `TPDOCS_SEM_TRATAMENTO_CALCULADORA` em
  `ParametroCalculoSimplesService` e `SEM_TRATAMENTO_CALCULADORA`/`semTratamentoCalculadora()` em
  `SiglasDFeEnum` (este, inconsistente com o outro e sem uso).

## [0.0.7] - 2026-10-22

### Modificado

- Ajuste nos testes unitários para serem compatíveis com a nova versão do Banco de Dados SQLite

## [0.0.6] - 2026-10-22

### Adicionado

- Documentação exigida para publicação no Github RFB
