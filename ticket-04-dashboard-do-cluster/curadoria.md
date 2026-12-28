# Curadoria: Ticket 04

## O que foi entregue

`cluster-retrato`: 1074 linhas de Python sem dependência, 49 testes de unidade, 89
verificações de ponta a ponta (eram 41 e 66 antes da rodada 2), 5 ADRs, PRD, TRD e um
ciclo OpenSpec arquivado. Lê seis
tipos de recurso do cluster corrente e degrada de forma legível nos três cenários de falha
de ambiente.

## O que o ticket pedia e o que mudou de ideia pelo caminho

As cinco decisões em aberto foram todas para ADR, e **duas delas mudaram depois de
escritas**, porque a medição discordou:

| ADR | Decisão | Mudou? |
|---|---|---|
| 001 | Python 3 + `http.server` + HTML no servidor | não |
| 002 | `kubectl` como subprocesso + lista branca | **sim**, em três pontos |
| 003 | consulta sob demanda | não |
| 004 | `EndpointSlice` primário, `Endpoints` como alternativa | **sim**, a pergunta mudou |
| 005 | o mínimo do RF-02 + os três cenários de falha | não |

## As seis coisas que a medição desmentiu

Esta é a parte que vale guardar. Em todos os cinco casos eu tinha escrito uma coisa e o
cluster disse outra.

**1. `--request-timeout` não limita o comando.** Eu havia escrito no ADR-002
"`--request-timeout` fixo, para a tela não pendurar". Medido contra um IP não roteável: sem
teto, travou **além de 70s**; com `--request-timeout=5s`, levou **25s**. O `kubectl` repete
a descoberta de grupos da API e os tempos somam. Precisou de um segundo teto, do lado da
aplicação, matando o **grupo** de processos: matar o PID deixa órfão.

**2. Credencial expirada é indistinguível de credencial inválida.** Construí três
kubeconfigs: token inválido, JWT com `exp` no passado, e certificado de cliente expirado
assinado pela **CA real do cluster**. Os três devolvem
`error: You must be logged in to the server (Unauthorized)`, `exit 1`. O CA-06 pede
"credencial expirada ... distinguível de cluster fora": é distinguível de cluster fora, e
**não** é distinguível de inválida. A tela diz "expirada, inválida ou revogada". A única
exceção é o `exec` plugin, em que o provedor informa.

**3. Contar endpoints responde a pergunta errada.** O PRD dizia que "ausência de endpoint
explica 'subiu mas não responde'". Medido: nos namespaces com `CrashLoopBackOff` e
`ImagePullBackOff`, o objeto `Endpoints` **tem** `subsets`, populado com
`notReadyAddresses`. Contar endpoints acusa só o caso do selector e passa batido nos outros
dois. Virou `prontos/total`, e `0/0` contra `0/3` conta histórias diferentes. **Corrigiu o
PRD, o RF-02, o CA-03 e a skill do Ticket 02.**

**4. O cabeçalho mentia sobre qual cluster estava lendo.** A primeira versão lia o
kubeconfig como texto e pegava o primeiro `server:` do arquivo. Num kubeconfig com vários
clusters, isso é o servidor errado: a tela anunciou um endpoint de EKS enquanto lia um k3d
local. **Nenhum critério de aceite olhava o cabeçalho**: apareceu ao ler a saída.

**5. Minha própria varredura de segurança me pegou.** Na primeira execução, o teste do CA-08
falhou acusando o literal `"run"`: dentro do próprio auditor, no conjunto de nomes de
método de `subprocess` que ele procura. Verdadeiro positivo da regra aplicado ao vocabulário
de quem a aplica. Isentei o auditor e declarei a isenção, em vez de encurtar a lista de
verbos.

**6. A tela pintava de vermelho 16 pods saudáveis, violando a regra que o próprio projeto
cita.** Achado depois, quando as skills passaram a carregar de verdade e um sub-agente foi
olhar o painel. A coluna "estado" tinha a guarda `if quebrado`; a coluna "causa" não tinha.
Qualquer pod com `lastState.terminated.reason` saía com a causa em vermelho, e um reinício
de nó havia deixado `reason: Unknown` em quase tudo. Medido: **16 células vermelhas em pods
saudáveis contra 2 legítimas.**

A regra violada é a que a skill de triagem do Ticket 02 escreve e que o TRD deste ticket
**cita textualmente**: `state: running` significa que `lastState` é história. O conhecimento
estava escrito, versionado e citado, e o código que o cita o ignorou.

E o conserto introduziu um segundo defeito: `bool({})` tratando `running: {}` como "não
rodando". É a **mesma classe de erro** do `endpoints: null` sobre a qual eu escrevi o
ADR-004 inteiro, confundir presença de chave com veracidade do valor. O teste novo pegou na
hora. Detalhe em `docs/03-registro-das-skills.md`.

## O que o agente entendeu diferente do que eu escrevi

O código deste ticket foi escrito pelo agente a partir da spec e do TRD. Em quatro pontos o
texto dizia uma coisa e a implementação fez outra, e nos quatro o defeito só apareceu
olhando a saída real, nunca nos critérios de aceite:

| O que estava escrito | O que o agente implementou | Onde apareceu |
|---|---|---|
| "Leitura restrita ao contexto corrente" (spec `retrato-do-cluster`) | o primeiro `server:` do arquivo kubeconfig, que num kubeconfig com vários clusters é o servidor errado | o cabeçalho anunciando o endpoint de outro cluster (item 4 acima) |
| o TRD cita a regra da skill de triagem: `state: running` significa que `lastState` é história | a causa recebia `lastState` sempre | 16 células vermelhas em pods saudáveis (item 6 acima) |
| "buscar recursos por nome" | a busca valia para pods, deployments e services, e não para eventos | `?ns=nyx-prod&q=api` trazendo o Postgres nos eventos (rodada 2, item 5) |
| "extrair o motivo da falha dos campos de estado do container", com o exemplo `waiting: CrashLoopBackOff` + `lastState: OOMKilled` | o exemplo, e não o requisito: `terminated` sem `waiting` caía na condição genérica | seis coletas seguidas sem a causa (rodada 2, item 6) |

Em três o texto não deixava dúvida. A da busca tinha uma leitura estreita possível,
"recursos" como as três tabelas de objetos, e o agente ficou com ela. O padrão das quatro é
o mesmo: o agente implementou o caso que a spec descrevia, ou a leitura mais estreita que
cabia na frase, e parou ali. É o argumento para critério de aceite que olhe a tela, e não só
o dado, que é o que a rodada 2 passou a fazer.

## O erro de método que repeti

No registro das skills eu escrevi que a reference de triagem do Ticket 02 estava incompleta
sobre endpoints. **Fui conferir e ela não estava**: tinha os dois modos de quebra, a
comparação e o idioma correto. Afirmei sobre um documento meu sem reler o documento.

É o **mesmo erro do Ticket 01**, onde eu inventei três regras do Padrão de Manifests e só
descobri quando o anexo chegou. Duas ocorrências do mesmo padrão em quatro tickets: eu
confio na minha memória de um documento mais do que no documento. A correção que funciona é
mecânica, não de disciplina: reler antes de afirmar, sempre que a afirmação for sobre
conteúdo de arquivo.

## O que ficou de fora, e por quê

| Fora | Motivo |
|---|---|
| **logs** | fura a lista branca do ADR-002 e exige `pods/log`. Primeiro da próxima fatia, e vai reabrir o ADR-002 |
| **RBAC somente-leitura como camada de garantia** | a dívida que o Ticket 02 registrou e que este ticket **não pagou**. Em produção seria a primeira camada. Aqui o contexto restrito foi usado como **cenário de teste**, não como proteção |
| **`exec`, métricas, multicluster, YAML view, histórico** | escopo, pelo ADR-005 |
| **paralelizar os seis `LIST`** | ganho imperceptível em cluster de 2 nós |

## O que a validação não prova

Registrado porque verificações verdes dão uma sensação de cobertura que não corresponde (a
rodada 2, abaixo, é a prova: 66 `[ok]` e três defeitos visíveis na tela):

- **o caminho de `Endpoints` só roda por injeção no teste.** Este cluster tem
  `discovery.k8s.io/v1`, então a alternativa nunca é exercitada de verdade. Valida a
  normalização, não a detecção
- **a soma de N `EndpointSlice` por Service não é exercitada com N > 1.** Medido: 14 pares
  `(namespace, service)`, máximo 1 slice cada. O código soma; o teste não prova
- **a classificação depende do texto do `kubectl`**, medido em v1.33.13 e, na rodada 2,
  em v1.34.1, com os mesmos rótulos nos nove modos. Outra versão pode cair em
  `nao_classificada`: degrada para feio, não para errado, que é o motivo de esse rótulo
  existir
- **a altura das capturas em PNG é estimada** a partir do HTML, porque o modo headless
  fotografa a janela e não a página. Sobra branco no rodapé; se faltasse, a tabela sairia
  cortada, e o texto completo de cada tela está em `evidencias/telas/`
- **nada foi medido em cluster grande.** `get pods -A` carrega um JSON único na memória, e
  os seis `LIST` são sequenciais
- **a varredura do CA-08 prova que não há verbo de escrita no fonte.** Não prova que a
  credencial em uso não poderia escrever
- **a aplicação não tem autenticação.** Mitigado por bind em loopback e aviso na exposição;
  não resolvido

## O custo

| Etapa | Observação |
|---|---|
| medir os nove modos de falha | a parte mais cara, e a que mais mudou o projeto. Construir o certificado expirado assinado pela CA real do k3d foi o passo que deu o achado nº 2 |
| escrever os 5 ADRs | dois foram reescritos depois do código |
| o ciclo OpenSpec | rápido, porque `openspec templates` resolveu a dúvida de formato que o Ticket 03 errou: os cabeçalhos do `proposal.md` são **em inglês** |
| a implementação | a camada de normalização é curta; a classificação de falha e o HTML são a maior parte |
| a validação | 66 verificações. 7 falharam na primeira rodada, todas por defeito do **extrator de texto do `validar.sh`**, que quebrava linha em cada célula de tabela |

## Rodada 2: o que a revisão de dezembro pegou

A revisão apontou dois problemas. Os dois eram verdadeiros, e consertá-los no cluster real
achou mais cinco.

### O que a revisão apontou

**1. O Job de migração do fake-shop falhava, e o script não o recriava.** Eram dois
defeitos que se escondiam um atrás do outro. O manifesto do Ticket 01 montava só `/tmp` no
Job, e o `emptyDir` escondia o `/tmp/metrics` que a imagem traz: a importação de `index.py`
morre com `ValueError: ... PROMETHEUS_MULTIPROC_DIR ... must be set and be a directory`. E o
`subir-workload.sh` apagava o Job e não criava outro. Enquanto o script não recriava, ninguém
via o Job falhar; consertar só o script teria exposto o manifesto. Sem migração não há
tabela `products`, `GET /` responde 500, e `GET /` é a readiness. Reprodução antes e depois em
`evidencias/job-de-migracao-antes-e-depois.txt`; o conserto do manifesto está em
`../ticket-01-padrao-de-manifests/manifests/fake-shop/DECISOES.md`, item 3.1.

**2. A evidência era só `[ok]`, sobre os namespaces do Ticket 02.** Nenhuma tela, e nada de
`nyx-dev` nem de `orion-prod`. Hoje o `validacao.txt` traz, abaixo de cada bloco de
verificações, a tela que elas leram; os dois projetos do Ticket 01 entram como
pré-requisito verificado; e as 16 telas existem também em PNG, fotografadas da aplicação
servindo por HTTP.

### O que o conserto achou, e nenhum `[ok]` tinha pegado

**3. Reexecutar o `subir-workload.sh` esvaziava os dois bancos.** O script aplicava o
manifesto cru e trocava a imagem depois, com `set image`. Na segunda execução o apply
devolvia a imagem de `registry.metacortex.io`; os Postgres têm `strategy: Recreate` e dados
em `emptyDir`, então eram derrubados e voltavam vazios. Medido na reexecução: as duas
réplicas do `orion-web` com `Readiness probe failed: HTTP probe failed with statuscode: 500`.
Agora o script renderiza o manifesto antes do apply e segue a ordem de um deploy (banco,
migração, aplicação). Prova em `evidencias/subir-workload-reexecucao.txt`: `kubectl diff`
dos objetos renderizados sai vazio, e são os mesmos pods antes e depois.

**4. A tela pintava de vermelho o pod da migração que deu certo.** Pod de Job concluído
tem `ready: false` em todos os containers, e a coluna "prontos" mostrava `0/1` em vermelho
ao lado de `Succeeded`. Apareceu na primeira tela do `orion-prod` sadio. Agora sai
`concluído`, em cinza.

**5. A busca por nome não filtrava os eventos.** `?ns=nyx-prod&q=api` filtrava pods,
deployments e services e trazia o agendamento do Postgres na tabela de eventos. A
verificação de outubro passou porque, naquele cluster, nenhum evento recente citava o
Postgres; num cluster recém-criado, falhou. Agora a busca vale para o objeto do evento.

**6. Em CrashLoop, a tela perdia o `OOMKilled` metade do tempo.** O container alterna entre
`waiting: CrashLoopBackOff` (o intervalo de back-off) e `terminated: OOMKilled` (acabou de
morrer). No segundo estado não há `waiting`, e a tela caía na condição genérica
`ContainersNotReady`. Medido: seis coletas seguidas em 30 s, com `restartCount` 36, todas
sem a causa. Agora `terminated` sem `waiting` vira estado `Terminated` com a razão como
causa, e causa e histórico podem aparecer juntos. O CA-04 aceita os dois estados, porque a
tela mostra o que o cluster tinha naquele instante.

**7. A trava de contexto não existia.** Os dois scripts de laboratório criam namespaces,
Secrets e RBAC de cluster no contexto **corrente**, e recriar o cluster de laboratório nesta
rodada trocou o contexto corrente da estação. Agora eles recusam rodar fora de cluster
local. O `preparar-cenarios-de-falha.sh` também passou a usar o usuário do contexto do
laboratório, e não o primeiro da lista do kubeconfig, e cada kubeconfig de cenário ganhou
um contexto com o nome do cenário (`lab-fora`, `lab-token-expirado`, `lab-restrito`...).
Antes todos se chamavam `c`, e é esse nome que aparece no cabeçalho da tela de falha.

Os itens 4 a 6 viraram seis testes de unidade novos (43 para 49), com recortes do JSON real.

**E a spec?** Os três consertos de tela fazem o código cumprir requisitos que a spec já
tinha: "buscar recursos por nome" (os eventos são parte do retrato) e "extrair o motivo da
falha dos campos de estado do container". Nenhum requisito mudou, então não abri change no
OpenSpec. O que faltava eram **cenários**: nenhum cobria pod de Job concluído, container
recém-morto sem `waiting` ou busca sobre eventos, e foi por isso que os três passaram pela
validação de outubro. Ficam como candidatos para a próxima change; hoje os testes de
unidade cobrem os três.

### O que isso diz sobre a validação de outubro

Eu tinha escrito, nesta mesma curadoria, que 66 verificações verdes davam uma sensação de
cobertura que não correspondia. A rodada 2 é a medida disso: três defeitos de tela que
qualquer pessoa veria olhando a tela, e que nenhum grep olhava. O `[ok]` é o resumo de uma
evidência, não a evidência. A tela deveria ter estado no `validacao.txt` desde a primeira
versão, e é o que eu faria diferente.

Ambiente da rodada 2: o cluster de laboratório foi recriado, k3d `metacortex` com k3s
v1.35.5 (era v1.31.5), `kubectl` v1.34.1 (era v1.33.13), Python 3.12. A classificação de
falha por texto do `kubectl` reconheceu os nove modos na versão nova sem mudança.

**O arquivo de medição tinha oito dos nove modos.** O TRD, o ADR-002 e os testes falam em
nove, e a tabela do TRD lista os nove; o `evidencias/modos-de-falha.txt` de outubro não
tinha a linha da CA errada, o único modo que fica fora dos três cenários do RF-04. Não
havia script no repositório que o gerasse. Agora `laboratorio/medir-modos-de-falha.sh`
mede os nove com o kubeconfig de cada cenário (o da CA errada passou a ser gerado pelo
`preparar-cenarios-de-falha.sh`) e grava, para cada um, o código de saída, o tempo, a
primeira linha do `stderr` e o rótulo que a aplicação dá. A CA errada saiu com a mesma
mensagem que o TRD registrou em outubro, e com o rótulo `tls_desconhecido`.

## Se eu fizesse de novo

- **mediria os modos de falha antes de escrever o ADR-002.** Os três pontos que mudaram no
  ADR teriam entrado na primeira versão
- **colocaria um critério de aceite sobre o cabeçalho.** O defeito nº 4 passou porque
  nenhum critério olhava para lá, e era o campo mais visível da tela
- **não escreveria "credencial expirada" em nenhum requisito** antes de confirmar que o
  `kubectl` distingue. O RF-04 e o CA-06 usam uma palavra que o ambiente não suporta, e o
  ticket teve que explicar isso em vez de cumprir
