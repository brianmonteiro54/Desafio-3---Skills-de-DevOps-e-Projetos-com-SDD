# Ticket 03: Inventário e drift de VM por SSH

Primeira peça do substituto do **Roster**: uma ferramenta de linha de comando que audita uma
VM por SSH, sem agente, e compara o que encontra com o baseline versionado do parque.

Projeto completo, com o arco de spec antes do código.

## Onde está cada item do `Entregue.`

| Item pedido | Onde está |
|---|---|
| **Os documentos de spec (PRD, TRD e ADRs)** | `docs/01-prd.md`, `docs/02-trd.md`, `docs/adr/` (quatro ADRs). O brainstorm que os antecede está em `docs/00-brainstorm.md` |
| **Artefatos do ciclo OpenSpec: proposta, tarefas, specs e o que foi arquivado** | `roster-inventario/openspec/changes/archive/2026-10-23-inventario-e-drift-de-vm/`: `proposal.md`, `design.md`, `tasks.md`, `specs/inventario-de-host/spec.md`. A spec principal resultante: `roster-inventario/openspec/specs/inventario-de-host/spec.md` |
| **O código** | `roster-inventario/roster_inventario.py`, mais os dois baselines |
| **Evidência: a saída nos dois formatos** | JSON e Markdown de cada execução, lado a lado: `evidencias/conforme-baseline-laboratorio.{json,md}`, `evidencias/conforme-baseline-parque.{json,md}`, `evidencias/desvios.{json,md}`. O Markdown também está inline em `evidencias/validacao.txt`, seções CA-01 a CA-03 |
| **Evidência: o código de retorno** | `evidencias/validacao.txt`, impresso após cada execução (`codigo de saida: N (esperado N)`) |
| **Evidência: host inalcançável** | `evidencias/validacao.txt`, seção CA-04, quatro casos: porta sem SSH, chave recusada, nome que não resolve, chave privada inexistente |
| **Evidência: a segunda execução com o mesmo resultado** | `evidencias/desvios-execucao-1.json` e `evidencias/desvios-execucao-2.json`, e o `diff` entre os dois em `evidencias/validacao.txt`, seção CA-05 |
| **A curadoria** | `curadoria.md` |

Tudo em `evidencias/` é saída gravada pelo `./validar.sh` em 2026-12-18, contra os dois hosts
do laboratório no ar. O cabeçalho de `validacao.txt` registra a estação (kernel, swap), a
versão da ferramenta e os containers que estavam de pé.

## Os cinco critérios de pronto

Todos verificados por execução real contra host alcançável por SSH. `./validar.sh` reproduz.

| # | Critério | Resultado medido (2026-12-18) |
|---|---|---|
| **CA-01** | host conforme sai sem nenhum desvio | **0 desvios, `rc=0`** contra `baseline-laboratorio.yaml`: 8 conformes, 1 `nao_verificado` |
| **CA-01b** | o mesmo host contra o baseline do parque | **1 desvio, só `swap.habilitado` (crítico)**, e `rc=1`. É o swap de 4G da **estação**, que o container compartilha. `kernel.versao_minima` saiu **conforme** porque o kernel da estação hoje é 6.18 ≥ 6.5. Os dois comportamentos são os previstos no ADR-004: o veredito dessas duas regras é o do host |
| **CA-02** | cada desvio com a severidade do baseline | **6 desvios: 4 críticos, 2 altos**. `rc=1`. Críticos: chave de origem desconhecida, porta 111 e 9100 públicas, 9100 em `*`, swap. Altos: `chrony` e `containerd` ausentes, `rpcbind.socket` ativo |
| **CA-03** | regra não verificável, separada de conforme | `ssh.login_de_root` como `nao_verificado`, motivo `exige privilegio que o usuario da coleta nao tem`. No resumo: `conforme 4`, `desvio 6`, `nao_verificado 1`: **não somado em conforme** |
| **CA-04** | host inalcançável explica, sem stack trace | 4 casos, todos `rc=2` e sem bloco de conformidade, cada um com mensagem própria: `nada escutando na porta de SSH`, `autenticação recusada pelo host: a chave não foi aceita`, `o nome do host não resolve`, `o arquivo de chave privada informado não existe` |
| **CA-05** | a segunda execução devolve o mesmo resultado | **mesmo veredito nas 11 regras**, e o `diff` entre os dois JSONs tem uma única linha: `coletado_em` |
| **RE-03** | a chave privada não aparece em saída nenhuma | conteúdo, caminho, cabeçalho PEM e traceback: **todos ausentes** |

A evidência anterior a esta (commit de outubro) foi gravada com o laboratório **fora do ar**:
todas as seções saíam `nada escutando na porta de SSH` e os blocos que leem JSON estouravam.
A revisão apontou, e o que mudou está na seção "Rodada 2" de `curadoria.md`.

## As quatro decisões registradas

| ADR | Decisão | Descartados |
|---|---|---|
| **001** | `ssh` do sistema como subprocesso, com `ControlMaster` | biblioteca SSH na linguagem; transporte de orquestração |
| **002** | terceiro veredito `nao_verificado`, com motivo | abortar; reportar conforme; reportar desvio |
| **003** | Python 3, biblioteca padrão + PyYAML | Go; shell |
| **004** | containers com systemd, e as duas regras que eles não podem satisfazer | VM de verdade; localhost; mock do transporte |

O ADR-004 **não estava na lista** que o ticket manda registrar. Entrou porque limita o que
os critérios de aceite conseguem demonstrar, e deixar isso implícito seria apresentar como
provado algo que não foi.

## Como rodar

```bash
# 1. laboratorio: dois hosts com systemd, portas 2201 (conforme) e 2202 (desvios)
./laboratorio/subir.sh

# 2. auditar
cd roster-inventario
python3 roster_inventario.py \
    --host 127.0.0.1 --porta 2202 --usuario auditor \
    --chave ~/desafio03-lab/t03/chaves/auditor \
    --baseline baseline.yaml --formato ambos

# 3. validar os cinco critérios
cd .. && ./validar.sh
```

**Pré-requisitos:** `python3` ≥ 3.9 com PyYAML, `ssh` no PATH, `docker` para o laboratório.

**Códigos de saída:** `0` conforme · `1` há desvio · `2` inalcançável ou erro de uso.

## Por que há dois baselines

`baseline.yaml` é o do parque, como o ticket entrega. `baseline-laboratorio.yaml` é **o
mesmo menos duas regras**, e existe por um motivo registrado em ADR-004: container
compartilha o kernel e o namespace de swap do host, então `kernel.versao_minima` e
`swap.habilitado` são veredito do host e não do container auditado.

**Não é o padrão afrouxado para o teste passar.** A validação do CA-01 é em duas partes: o
host conforme sai com zero desvios contra o baseline do laboratório (provando a lógica)
e, contra o do parque, **só kernel e/ou swap** podem aparecer como desvio, e nada mais.
Qual dos dois aparece depende da estação: na rodada de outubro (kernel 5.15, swap ligado)
eram os dois; na de dezembro (kernel 6.18, swap ligado) é só o swap. O veredito seguiu o
host, que é exatamente o que o ADR-004 diz. A diferença entre os arquivos é auditável por
`diff`.

## Três coisas que a implementação me obrigou a consertar

**`dbus` não estava na spec**, e sem ele `systemctl` falha para usuário comum por SSH,
quatro regras saíram como `nao_verificado` na primeira validação. Eu havia validado o
laboratório com `docker exec`, que roda como **root**. A ferramenta estava certa; o
laboratório não exercitava o que devia.

**Host key de container recriado barrou a ferramenta**, e ela está certa:
`StrictHostKeyChecking=accept-new` recusa host cuja chave mudou. Não afrouxei: o
`subir.sh` limpa a entrada obsoleta, com o motivo escrito.

**Escrevi `## Por quê` onde o schema do OpenSpec espera `## Why`.** O `validate` passou e o
`archive` avisou. A regra estava no `config.yaml` que eu mesmo gerei, e eu não li.

Detalhe das três, e do que o agente entendeu diferente do que eu escrevi, em
`curadoria.md`.
