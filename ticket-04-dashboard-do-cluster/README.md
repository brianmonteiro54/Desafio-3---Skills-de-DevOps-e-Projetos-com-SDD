# Ticket 04: Dashboard de leitura do cluster

`cluster-retrato`: aplicação local que lê o cluster corrente do kubeconfig e mostra o
retrato de um namespace numa tela. Encurta os primeiros minutos de um chamado. **Não
substitui o terminal.**

Somente leitura, e a garantia está no projeto: toda chamada ao cluster passa por uma função
única com lista branca de comandos, e um teste varre o próprio fonte procurando verbo de
escrita.

## Como subir

```bash
# 1. workload de laboratório:
#    - kube-news em nyx-dev e fake-shop em orion-prod, SADIOS, com os manifests do Ticket 01
#    - os três chamados do Ticket 02, QUEBRADOS de propósito (nyx-prod, orion-stg, nyx-stg)
./laboratorio/subir-workload.sh

# 2. a aplicação (loopback por padrão, porta 8777)
python3 cluster-retrato/cluster_retrato.py
#   -> http://127.0.0.1:8777
```

Requisitos: `kubectl` no PATH, um kubeconfig com contexto corrente, Python 3.9+. **Nenhuma
dependência de pacote.** O `subir-workload.sh` usa PyYAML para renderizar os manifests.

Os dois scripts de laboratório **recusam rodar fora de um cluster local** (`k3d-*`, `kind-*`,
`minikube` e afins): eles criam namespaces, Secrets e RBAC no contexto corrente, e
`k3d cluster create` troca o contexto corrente sem perguntar.

Opções úteis:

```bash
python3 cluster-retrato/cluster_retrato.py --help
  --endereco          endereço de escuta (padrão 127.0.0.1)
  --porta             padrão 8777
  --teto-externo      segundos para o comando kubectl inteiro (padrão 20)
  --teto-requisicao   segundos por requisição, passado ao kubectl (padrão 8)
  --auditar           roda a varredura do CA-08 no próprio fonte e sai
  --uma-vez           coleta, imprime o HTML em stdout e sai
  --namespace         namespace selecionado, com --uma-vez
```

## Como validar

```bash
./laboratorio/subir-workload.sh             # os projetos sadios e os chamados quebrados
./laboratorio/preparar-cenarios-de-falha.sh # os kubeconfigs quebrados de propósito
./validar.sh                                # vereditos + o texto de cada tela
./laboratorio/capturar-telas.sh             # as mesmas telas em PNG (Edge/Chrome headless)
./laboratorio/medir-modos-de-falha.sh       # os nove modos de falha, com o rótulo de cada um
```

Última execução (2026-12-28, k3d `metacortex`, k3s v1.35.5, `kubectl` v1.34.1):
**89 verificações, 0 falhas**, 49 testes de unidade. Em `evidencias/validacao.txt` cada
seção traz, logo abaixo dos `[ok]`, **a tela que as verificações leram**.

> `preparar-cenarios-de-falha.sh` gera kubeconfigs com token e chave privada de verdade
> (descartáveis, de um cluster local) em `~/desafio03-lab/t04`, **fora do repositório**.
> Nada disso entra no git.
>
> O token do contexto restrito do CA-07 vale **24 horas**. Passado esse prazo o CA-07 falha
> com credencial rejeitada, que é o CA-06 acontecendo no lugar errado. Rode
> `preparar-cenarios-de-falha.sh` de novo antes de validar.

## Entregue

| O ticket pedia | Onde está |
|---|---|
| brainstorm do recorte | `docs/01-brainstorm-e-prd.md` |
| PRD com requisitos e critérios de aceite | `docs/01-brainstorm-e-prd.md` |
| TRD | `docs/02-trd.md` |
| decisão 1: linguagem e stack | `docs/adr/ADR-001-linguagem-e-stack.md` |
| decisão 2, como falar com a API | `docs/adr/ADR-002-acesso-a-api.md` |
| decisão 3, como atualizar a tela | `docs/adr/ADR-003-atualizacao-da-tela.md` |
| decisão 4: `Endpoints` ou `EndpointSlice` | `docs/adr/ADR-004-fonte-dos-endpoints.md` |
| decisão 5: recorte da primeira fatia | `docs/adr/ADR-005-recorte-da-primeira-fatia.md` |
| ciclo OpenSpec | `cluster-retrato/openspec/` (arquivado) |
| implementação | `cluster-retrato/cluster_retrato.py` |
| **pré-requisito: dois projetos no ar com os manifests do Ticket 01** | kube-news em `nyx-dev` e fake-shop em `orion-prod`. Telas: `evidencias/capturas/02-nyx-dev.png` e `03-orion-prod.png`, texto em `evidencias/telas/`. Subida real do zero e reexecução: `evidencias/subir-workload-do-zero.txt` e `subir-workload-reexecucao.txt` |
| **a aplicação rodando contra o cluster** | `evidencias/capturas/` (16 PNG da tela servida) e `evidencias/telas/` (o texto das mesmas 16 telas) |
| **os três cenários de falha do ambiente** | cluster que não responde: `capturas/10-*`; credencial expirada ou rejeitada: `capturas/11-*` (cinco variantes); permissão negada para um tipo: `capturas/12-*` e `13-*`, este com o `orion-prod` sadio |
| validação | `validar.sh` → `evidencias/validacao.txt` |
| o Job de migração do fake-shop, antes e depois do conserto | `evidencias/job-de-migracao-antes-e-depois.txt` |
| registro do comportamento das skills | `docs/03-registro-das-skills.md` |
| curadoria: onde a spec precisou ser corrigida | `curadoria.md`, "As seis coisas que a medição desmentiu" e "Rodada 2" |
| curadoria: o que o agente entendeu diferente do que eu escrevi | `curadoria.md`, seção de mesmo nome |
| curadoria: a justificativa estendida de cada decisão em aberto | cada ADR em `docs/adr/` compara a escolhida com pelo menos duas descartadas (ADR-001 e ADR-005, com três), com o que se ganha e o que se perde em cada descartada |

## As telas

| Captura | O que mostra |
|---|---|
| `00-visao-geral.png` | a primeira tela do plantão: os cinco namespaces, os dois sadios com zero quebrados e os três chamados com a contagem |
| `02-nyx-dev.png` | kube-news sadio: 1/1 com readiness declarada (sem a marca de prontidão presumida), endpoints 1/1 |
| `03-orion-prod.png` | fake-shop sadio: `orion-web` 2/2, endpoints 2/2, o pod da migração como `concluído` |
| `01-nyx-prod.png` | chamado 1: `CrashLoopBackOff` com `OOMKilled` na mesma linha, Deployment 0/2, Service 0/2 |
| `04-nyx-prod-busca-api-http.png` | a busca por nome, servida por HTTP: só o que tem `api` no nome, inclusive nos eventos |
| `05-nyx-stg.png` | chamado 3: Service 0/0, "nenhum pod casa com o selector" |
| `06-orion-stg.png` | chamado 2: `ImagePullBackOff`, com a tag errada no evento |
| `10-falha-cluster-fora.png`, `10-falha-cluster-blackhole.png` | **falha 1**: porta fechada e IP não roteável, os dois como `cluster_inacessivel`, sem stack trace |
| `11-falha-credencial-*.png` | **falha 2**: token inválido, JWT expirado e certificado expirado como `credencial_rejeitada` ("expirada, inválida ou revogada"); `exec` que informa a expiração como `credencial_expirada`; `exec` ausente como `plugin_ausente` |
| `12-…-nyx-prod.png`, `13-…-orion-prod.png` | **falha 3**: eventos negados ao contexto restrito, o resto da tela preenchido |

## Critérios de aceite

| # | Critério | Como é verificado |
|---|---|---|
| PRÉ | kube-news e fake-shop no ar, com os manifests do Ticket 01 | `nyx-dev` 1/1 e `orion-prod` 2/2, zero quebrados, Job `succeeded=1`, nenhuma readiness em 500 |
| CA-01 | os seis itens do RF-02 contra o cluster real | `validar.sh`, + `GET /` por HTTP |
| CA-02 | `readyReplicas` ausente aparece como `0/N` | `nyx-prod/nyx-api` → `0/2` |
| CA-03 | Service por endpoints prontos/total | `nyx-stg` → `0/0`, `nyx-prod` → `0/2` |
| CA-04 | `CrashLoopBackOff` com `OOMKilled`, apesar de `phase: Running` | `nyx-prod` |
| CA-05 | cluster que não responde, sem stack trace | porta fechada **e** IP não roteável |
| CA-06 | credencial rejeitada, distinguível de cluster fora | 5 kubeconfigs (ver ressalva) |
| CA-07 | permissão negada em um tipo, os outros seguem | ServiceAccount sem `events`, em `nyx-prod` e no `orion-prod` sadio |
| CA-08 | nenhum caminho executa verbo de escrita | varredura por AST + portão em execução |

## Três coisas que a medição desmentiu

Detalhe em `curadoria.md`. O resumo:

**`--request-timeout` não limita o comando.** Contra um IP não roteável: sem teto, o
`kubectl` travou **além de 70s**; com `--request-timeout=5s`, levou **25s**. São dois tetos,
e o externo mata o grupo de processos.

**"Credencial expirada" não é afirmável.** Token inválido, JWT expirado e certificado de
cliente expirado assinado pela CA real do cluster devolvem a **mesma** linha
(`Unauthorized`, `exit 1`). A tela diz "expirada, inválida ou revogada". Só quando um `exec`
plugin informa a expiração é que ela é nomeada.

**Contar endpoints responde a pergunta errada.** Com pods em `CrashLoopBackOff` o objeto
`Endpoints` **tem** `subsets`, cheio de `notReadyAddresses`. A conta é `prontos/total`, e
`0/0` (selector não casa) conta história diferente de `0/3` (pods não sobem). Isto corrigiu
o PRD deste ticket **e** a skill do Ticket 02.

## Limitações conhecidas

- **sem autenticação.** Bind em loopback por padrão, aviso ao expor. Inadequado para uso
  compartilhado
- **RBAC somente-leitura não é usado como camada de garantia**: é a dívida que o Ticket 02
  registrou e que este ticket não pagou
- o caminho de `Endpoints` só roda por injeção no teste; este cluster tem
  `discovery.k8s.io/v1`
- a soma de N `EndpointSlice` por Service não é exercitada com N > 1 (o cluster tem 1)
- a classificação de falha casa texto do `kubectl`, medido em **v1.33.13** (outubro) e
  **v1.34.1** (dezembro); outra versão pode cair no rótulo `nao_classificada`, que mostra o
  erro cru em vez de arriscar rótulo errado
- nada medido em cluster grande: os seis `LIST` são sequenciais e `get pods -A` não pagina

## Nota sobre o workload de laboratório

`registry.metacortex.io` não existe, e o cofre de senhas também não. `subir-workload.sh`
**renderiza** os manifests do Ticket 01 antes do apply: troca a imagem pela pública
equivalente e preenche o placeholder vazio do Secret com a senha de laboratório. Só isso
muda, e só no que vai para o cluster. Efeito: a regra 3.7 do Padrão de Manifests fica
**satisfeita no artefato e insatisfeita no cluster**.

Isso não é descuido: é a diferença entre o que a skill do Ticket 01 julga (arquivo) e o que
a do Ticket 02 vê (estado). Está analisada em `docs/03-registro-das-skills.md`.

A ordem do apply é a de um deploy: banco, migração (o Job), aplicação. Reaplicar não muda
nada no cluster: `kubectl diff` dos objetos renderizados sai vazio e nenhum pod é recriado.
A versão anterior apagava o Job sem recriá-lo, e reaplicada esvaziava os dois Postgres
(`Recreate` com `emptyDir`); as duas estão na "Rodada 2" de `curadoria.md`.

## Estrutura

```
ticket-04-dashboard-do-cluster/
├── docs/
│   ├── 01-brainstorm-e-prd.md
│   ├── 02-trd.md
│   ├── 03-registro-das-skills.md
│   └── adr/ADR-001 … ADR-005
├── cluster-retrato/
│   ├── cluster_retrato.py           # a aplicação, 1 arquivo, zero dependência
│   ├── testes/teste_normalizacao.py # 49 testes: normalização + portão + classificação
│   └── openspec/                    # ciclo arquivado
├── laboratorio/
│   ├── subir-workload.sh            # T01 sadio + T02 quebrado, com trava de contexto
│   ├── preparar-cenarios-de-falha.sh
│   ├── capturar-telas.sh            # PNG da tela servida, um por cenário
│   └── medir-modos-de-falha.sh      # gera evidencias/modos-de-falha.txt
├── evidencias/
│   ├── validacao.txt                # 89 verificações, cada seção com a tela que leu
│   ├── telas/                       # o texto das 16 telas
│   ├── capturas/                    # as 16 telas em PNG
│   ├── job-de-migracao-antes-e-depois.txt
│   ├── subir-workload-do-zero.txt
│   ├── subir-workload-reexecucao.txt
│   └── modos-de-falha.txt           # os nove modos medidos, com exit, tempo e rótulo
├── validar.sh
├── curadoria.md
└── README.md
```
