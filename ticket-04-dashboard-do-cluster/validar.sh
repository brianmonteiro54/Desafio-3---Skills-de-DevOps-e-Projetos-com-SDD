#!/usr/bin/env bash
# Validação do Ticket 04: o pré-requisito do ticket e os critérios CA-01 a CA-08.
#
# Pré-requisitos:
#   laboratorio/subir-workload.sh             (os projetos do Ticket 01 sadios + os três
#                                              chamados do Ticket 02 quebrados)
#   laboratorio/preparar-cenarios-de-falha.sh (os kubeconfigs quebrados)
#
# Saída:
#   evidencias/validacao.txt   o veredito de cada verificação E, logo abaixo, a tela que ela
#                              olhou. O [ok] diz que o grep achou; a tela mostra o que havia.
#   evidencias/telas/*.txt     as mesmas telas, uma por arquivo
#   As capturas em PNG dos mesmos cenários saem de laboratorio/capturar-telas.sh.
set -uo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP="$AQUI/cluster-retrato/cluster_retrato.py"
LAB="${LAB:-$HOME/desafio03-lab/t04}"
TELAS="$AQUI/evidencias/telas"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TELAS"

OK=0; FALHOU=0

verde()  { printf '  \033[32m[ok]\033[0m     %s\n' "$1"; OK=$((OK+1)); }
vermelho(){ printf '  \033[31m[FALHOU]\033[0m %s\n' "$1"; FALHOU=$((FALHOU+1)); }
titulo() { printf '\n=== %s\n' "$1"; }

# conferir <descricao> <arquivo> <padrao-grep-E>
conferir() {
  if grep -qE "$3" "$2"; then verde "$1"; else vermelho "$1 (não achei: $3)"; fi
}
negar() {
  if grep -qE "$3" "$2"; then vermelho "$1 (achei o que não devia: $3)"; else verde "$1"; fi
}

# texto <html> -> texto legível, para os greps não dependerem de marcação
texto() {
  python3 - "$1" <<'PY'
import html, re, sys
BLOCO = r"tr|table|thead|tbody|h1|h2|h3|div|p|footer|header|form|pre|br|option|li|ul"
t = open(sys.argv[1], encoding="utf-8").read()
t = re.sub(r"<style.*?</style>", "", t, flags=re.S)
# célula vira separador ANTES da remoção geral, para a linha da tabela ficar inteira
t = re.sub(r"(?i)</t[dh]>", " | ", t)
t = re.sub(rf"(?i)</?({BLOCO})\b[^>]*>", "\n", t)
t = re.sub(r"<[^>]+>", "", t)          # o resto sai sem quebrar linha
t = html.unescape(t)
print("\n".join(l.strip() for l in t.splitlines() if l.strip()))
PY
}

# tela <kubeconfig|""> <namespace> <nome>: coleta uma vez e GUARDA o texto em telas/<nome>.txt
tela() {
  local kc="$1" ns="$2" saida="$TELAS/$3.txt" rotulo_kc
  if [ -n "$kc" ]; then export KUBECONFIG="$kc"; rotulo_kc="$(basename "$kc") (cenário de falha)"
  else unset KUBECONFIG; rotulo_kc="o da estação, contexto corrente"; fi
  python3 "$APP" --uma-vez --namespace "$ns" \
      --teto-externo 6 --teto-requisicao 3 > "$TMP/bruto.html" 2>"$TMP/bruto.err"
  local code=$?
  {
    printf '# tela: ?ns=%s (cluster_retrato.py --uma-vez: a mesma coleta e o mesmo HTML que GET / serve)\n' "$ns"
    printf '# kubeconfig: %s\n' "$rotulo_kc"
    printf '# gravada por validar.sh em %s\n' "$(date --iso-8601=seconds)"
    printf '# -----------------------------------------------------------------------\n'
    texto "$TMP/bruto.html"
    if [ -s "$TMP/bruto.err" ]; then
      printf '# ---- stderr da aplicação ----\n'; cat "$TMP/bruto.err"
    fi
  } > "$saida"
  unset KUBECONFIG
  return $code
}

# mostrar <nome>: a tela gravada entra no validacao.txt, logo abaixo das verificações dela
mostrar() {
  printf '\n  +-- tela evidencias/telas/%s.txt   (captura do mesmo cenário: evidencias/capturas/%s.png)\n' "$1" "$1"
  sed 's/^/  | /' "$TELAS/$1.txt"
  printf '  +-- fim da tela %s\n' "$1"
}

printf 'Validação do Ticket 04: cluster-retrato\n'
printf 'data: %s\n' "$(date --iso-8601=seconds)"
printf 'contexto corrente: %s\n' "$(kubectl config current-context 2>/dev/null)"
kubectl version -o json > "$TMP/versao.json" 2>/dev/null
printf 'kubectl: %s   servidor: %s\n' \
  "$(python3 -c 'import sys,json;print(json.load(open(sys.argv[1]))["clientVersion"]["gitVersion"])' "$TMP/versao.json" 2>/dev/null)" \
  "$(python3 -c 'import sys,json;print(json.load(open(sys.argv[1]))["serverVersion"]["gitVersion"])' "$TMP/versao.json" 2>/dev/null)"
printf 'python: %s\n' "$(python3 --version)"
printf 'namespaces no cluster: %s\n' "$(kubectl get ns -o name 2>/dev/null | sed 's#namespace/##' | paste -sd' ')"
printf 'cada seção traz, abaixo das verificações, a tela que elas leram (texto do HTML servido)\n'

# ---------------------------------------------------------------- PRÉ
titulo "PRÉ-REQUISITO: kube-news e fake-shop no ar, com os manifests do Ticket 01"
printf '  nyx-dev    <- ticket-01-padrao-de-manifests/manifests/kube-news/\n'
printf '  orion-prod <- ticket-01-padrao-de-manifests/manifests/fake-shop/\n'
printf '  (aplicados por laboratorio/subir-workload.sh: só imagem e senha trocadas no apply)\n'

tela "" "nyx-dev" "02-nyx-dev"
T="$TELAS/02-nyx-dev.txt"
conferir "nyx-dev: deployment nyx-api em 1/1"               "$T" "nyx-dev \| nyx-api \| 1/1"
conferir "nyx-dev: deployment nyx-postgres em 1/1"          "$T" "nyx-dev \| nyx-postgres \| 1/1"
conferir "nyx-dev: service nyx-api com 1/1 endpoints"       "$T" "nyx-dev \| nyx-api \| ClusterIP \| 1/1"
conferir "nyx-dev: service nyx-postgres com 1/1 endpoints"  "$T" "nyx-dev \| nyx-postgres \| ClusterIP \| 1/1"
conferir "nyx-dev: zero quebrados na tabela de namespaces"  "$T" "^nyx-dev \| 0 \| 0 \| 0 \| 0 \|"
negar    "nyx-dev: nenhum pod em prontidão presumida (todos têm probe)" "$T" "pronto \(sem probe\)"
mostrar 02-nyx-dev

tela "" "orion-prod" "03-orion-prod"
T="$TELAS/03-orion-prod.txt"
conferir "orion-prod: deployment orion-web em 2/2"            "$T" "orion-prod \| orion-web \| 2/2"
conferir "orion-prod: deployment orion-postgres em 1/1"       "$T" "orion-prod \| orion-postgres \| 1/1"
conferir "orion-prod: service orion-web com 2/2 endpoints"    "$T" "orion-prod \| orion-web \| ClusterIP \| 2/2"
conferir "orion-prod: o pod do Job de migração aparece concluído, não quebrado" \
         "$T" "orion-web-migracao-[a-z0-9]+ \| concluído \| Succeeded"
conferir "orion-prod: zero quebrados na tabela de namespaces" "$T" "^orion-prod \| 0 \| 0 \| 0 \| 0 \|"
negar    "orion-prod: nenhum pod em prontidão presumida (readiness em GET /)" "$T" "pronto \(sem probe\)"
# A readiness do fake-shop é GET /, que faz Product.query.all(). Sem a migração a tabela
# products não existe, GET / responde 500 e o orion-web nunca chega a 2/2. O 2/2 acima já
# prova que a migração rodou; as duas verificações abaixo confirmam pelos dois lados.
negar    "orion-prod: nenhuma readiness em 500 nos eventos" "$T" "statuscode: 500"
if kubectl -n orion-prod get job orion-web-migracao -o jsonpath='{.status.succeeded}' 2>/dev/null | grep -q '^1$'; then
  verde "orion-prod: Job/orion-web-migracao com status.succeeded=1"
else
  vermelho "orion-prod: Job/orion-web-migracao não concluiu"
fi
mostrar 03-orion-prod

# A visão geral, sem namespace: é a primeira tela que o plantão abre.
tela "" "" "00-visao-geral"
T="$TELAS/00-visao-geral.txt"
for ns in nyx-dev orion-prod nyx-prod orion-stg nyx-stg; do
  conferir "visão geral: namespace $ns listado" "$T" "^$ns \|"
done
conferir "visão geral: eventos pedem um namespace (get events -A é caro)" "$T" "selecione um namespace"
mostrar 00-visao-geral

# ---------------------------------------------------------------- CA-08
titulo "CA-08: nenhum caminho do código executa verbo de escrita"
if python3 "$APP" --auditar > "$TMP/auditoria.txt" 2>&1; then
  verde "varredura do fonte: $(tail -1 "$TMP/auditoria.txt")"
else
  vermelho "varredura do fonte acusou: $(cat "$TMP/auditoria.txt")"
fi

if python3 -m unittest discover -s "$AQUI/cluster-retrato/testes" -p 'teste_*.py' \
     > "$TMP/testes.txt" 2>&1; then
  verde "testes de unidade: $(grep -oE 'Ran [0-9]+ tests' "$TMP/testes.txt") OK"
else
  vermelho "testes de unidade falharam"
  tail -20 "$TMP/testes.txt" | sed 's/^/      /'
fi

# ---------------------------------------------------------------- CA-01
titulo "CA-01: os seis itens do RF-02 contra o cluster real (nyx-prod, chamado 1 do Ticket 02)"
tela "" "nyx-prod" "01-nyx-prod"
CA01="$TELAS/01-nyx-prod.txt"
for secao in Namespaces Pods Deployments Services Eventos; do
  conferir "seção $secao presente" "$CA01" "^${secao}"
done
conferir "filtro por namespace e busca por nome" "$CA01" "buscar por nome|filtrar"
conferir "hora da coleta no cabeçalho"           "$CA01" "coletado em"
conferir "contexto corrente no cabeçalho"        "$CA01" "contexto"
conferir "fonte dos endpoints declarada"         "$CA01" "contagem de endpoints via"
conferir "contagem de quebrados por namespace"   "$CA01" "quebrados"
mostrar 01-nyx-prod

titulo "CA-01b: a tela responde por HTTP, em loopback por padrão"
PORTA=8787
python3 "$APP" --porta "$PORTA" > "$TMP/srv.out" 2>"$TMP/srv.err" &
SRV=$!
for _ in $(seq 1 40); do
  ss -ltn 2>/dev/null | grep -q ":$PORTA " && break
  sleep 0.25
done
if ss -ltn 2>/dev/null | grep -q "127.0.0.1:$PORTA "; then
  verde "escutando em 127.0.0.1 (loopback) por padrão"
else
  vermelho "não escutou em loopback: $(ss -ltn 2>/dev/null | grep ":$PORTA " || echo nada)"
fi
if python3 - "$PORTA" > "$TMP/http.html" 2>"$TMP/http.err" <<'PY'
import sys, urllib.request
with urllib.request.urlopen(f"http://127.0.0.1:{sys.argv[1]}/?ns=nyx-prod&q=api",
                            timeout=40) as r:
    assert r.status == 200, r.status
    sys.stdout.write(r.read().decode())
PY
then
  { printf '# tela: GET /?ns=nyx-prod&q=api, servida por HTTP em 127.0.0.1:%s\n' "$PORTA"
    printf '# kubeconfig: o da estação, contexto corrente\n'
    printf '# gravada por validar.sh em %s\n' "$(date --iso-8601=seconds)"
    printf '# -----------------------------------------------------------------------\n'
    texto "$TMP/http.html"; } > "$TELAS/04-nyx-prod-busca-api-http.txt"
  T="$TELAS/04-nyx-prod-busca-api-http.txt"
  verde "GET / respondeu 200"
  conferir "filtro da query string aplicado (só pod com 'api')" "$T" "nyx-api"
  negar  "filtro excluiu o que não casa (postgres fora, inclusive dos eventos)" "$T" "nyx-postgres-"
  mostrar 04-nyx-prod-busca-api-http
else
  vermelho "GET / falhou: $(head -3 "$TMP/http.err")"
fi
kill "$SRV" 2>/dev/null; wait "$SRV" 2>/dev/null

# ---------------------------------------------------------------- CA-02
titulo "CA-02: readyReplicas ausente aparece como 0/N, não como erro (tela 01-nyx-prod, acima)"
conferir "deployment nyx-api em 0/2"    "$CA01" "nyx-api \| 0/2"
conferir "deployment saudável em 1/1"   "$CA01" "nyx-postgres \| 1/1"
negar    "nenhum rastro de exceção"     "$CA01" "Traceback|KeyError|TypeError"

# ---------------------------------------------------------------- CA-03
titulo "CA-03: Service por endpoints prontos/total, nos dois modos de vazio"
conferir "nyx-prod/nyx-api: 0/2, endpoints existem e não servem (tela 01-nyx-prod)" \
         "$CA01" "0/2 \| 2 endpoint\(s\) existem, nenhum pronto"
tela "" "nyx-stg" "05-nyx-stg"
conferir "nyx-stg/nyx-api: 0/0, selector não casa" \
         "$TELAS/05-nyx-stg.txt" "0/0 \| nenhum pod casa com o selector"
negar    "chave ausente e chave nula não quebraram" \
         "$TELAS/05-nyx-stg.txt" "Traceback|KeyError|TypeError"
mostrar 05-nyx-stg

# ---------------------------------------------------------------- CA-04
titulo "CA-04: CrashLoopBackOff com OOMKilled, apesar de phase: Running"
# Em CrashLoop o container alterna entre `waiting: CrashLoopBackOff` (intervalo de
# back-off) e `terminated: OOMKilled` (acabou de morrer). A tela mostra o estado que o
# cluster tinha NAQUELE instante, e os dois trazem OOMKilled como causa.
conferir "estado e causa juntos na mesma linha (CrashLoopBackOff ou Terminated, tela 01-nyx-prod)" \
         "$CA01" "(CrashLoopBackOff|Terminated) \| OOMKilled"
tela "" "orion-stg" "06-orion-stg"
conferir "ImagePullBackOff em orion-stg" "$TELAS/06-orion-stg.txt" "ImagePullBackOff"
conferir "a tag errada aparece no evento" "$TELAS/06-orion-stg.txt" "v1\.14\.2"
mostrar 06-orion-stg

titulo "RF-03: prontidão presumida é marcada como presumida (tela 01-nyx-prod)"
conferir "pod pronto sem probe é marcado" "$CA01" "pronto \(sem probe\)"
conferir "a ressalva é explicada"         "$CA01" "não está verificando"

# ---------------------------------------------------------------- CA-05
titulo "CA-05: falha 1, o cluster não responde"
for caso in fora blackhole; do
  if [ -f "$LAB/kubeconfig-$caso.yaml" ]; then
    tela "$LAB/kubeconfig-$caso.yaml" "orion-prod" "10-falha-cluster-$caso"
    T="$TELAS/10-falha-cluster-$caso.txt"
    conferir "[$caso] rótulo cluster_inacessivel" "$T" "cluster_inacessivel"
    conferir "[$caso] mensagem explica"           "$T" "não respondeu"
    negar    "[$caso] sem rastro de exceção"      "$T" "Traceback"
    conferir "[$caso] cabeçalho ainda presente"   "$T" "coletado em"
    negar    "[$caso] sem ruído de diagnóstico do kubectl" "$T" "Unhandled Error"
    mostrar "10-falha-cluster-$caso"
  else
    vermelho "[$caso] kubeconfig ausente: rode preparar-cenarios-de-falha.sh"
  fi
done
if pgrep -af 'kubectl.*10\.255\.255\.1|kubectl.*59999' >/dev/null 2>&1; then
  vermelho "sobrou processo kubectl órfão após o estouro"
else
  verde "nenhum processo kubectl órfão após os estouros"
fi

# ---------------------------------------------------------------- CA-06
titulo "CA-06: falha 2, credencial expirada ou rejeitada, distinguível de cluster fora"
declare -A ESPERADO=(
  [token-invalido]=credencial_rejeitada
  [token-expirado]=credencial_rejeitada
  [cert-expirado]=credencial_rejeitada
  [exec-falha]=credencial_expirada
  [exec-ausente]=plugin_ausente
)
for caso in token-invalido token-expirado cert-expirado exec-falha exec-ausente; do
  arq="$LAB/kubeconfig-$caso.yaml"
  if [ ! -f "$arq" ]; then vermelho "[$caso] kubeconfig ausente"; continue; fi
  tela "$arq" "orion-prod" "11-falha-credencial-$caso"
  T="$TELAS/11-falha-credencial-$caso.txt"
  conferir "[$caso] rótulo ${ESPERADO[$caso]}" "$T" "${ESPERADO[$caso]}"
  negar    "[$caso] não foi confundido com cluster fora" "$T" "cluster_inacessivel"
  negar    "[$caso] sem rastro de exceção" "$T" "Traceback"
  [ "$caso" = token-expirado ] && conferir "[$caso] 401 NÃO é afirmado como expiração" \
                                     "$T" "expirada, inválida ou revogada"
  [ "$caso" = exec-falha ] && conferir "[$caso] expiração É afirmada quando o provedor informa" \
                                 "$T" "provedor de autenticação informou"
  mostrar "11-falha-credencial-$caso"
done

# ---------------------------------------------------------------- CA-07
titulo "CA-07: falha 3, permissão negada em um tipo, os outros seguem na tela"
arq="$LAB/kubeconfig-restrito.yaml"
if [ -f "$arq" ]; then
  tela "$arq" "nyx-prod" "12-falha-permissao-negada-nyx-prod"
  T="$TELAS/12-falha-permissao-negada-nyx-prod.txt"
  conferir "eventos aparecem como negados"   "$T" "Permissão negada para eventos"
  conferir "o usuário negado é identificado" "$T" "serviceaccount:default:retrato-restrito"
  conferir "a tela diz que o resto vale"     "$T" "restante desta tela continua"
  conferir "pods continuam preenchidos, com estado e causa" "$T" "(CrashLoopBackOff|Terminated) \| OOMKilled"
  conferir "deployments continuam"           "$T" "nyx-api \| 0/2"
  conferir "services continuam"              "$T" "0/2 \| 2 endpoint"
  conferir "namespaces continuam"            "$T" "nyx-prod"
  negar    "a falha NÃO derrubou a tela"     "$T" "Não foi possível ler o cluster"
  negar    "sem rastro de exceção"           "$T" "Traceback"
  mostrar 12-falha-permissao-negada-nyx-prod
  # O mesmo contexto restrito olhando um projeto SADIO do Ticket 01: o retrato inteiro
  # vale, só a seção de eventos é negada.
  tela "$arq" "orion-prod" "13-falha-permissao-negada-orion-prod"
  T="$TELAS/13-falha-permissao-negada-orion-prod.txt"
  conferir "restrito em orion-prod: deployments 2/2 seguem na tela" "$T" "orion-prod \| orion-web \| 2/2"
  conferir "restrito em orion-prod: services 2/2 seguem na tela"    "$T" "orion-prod \| orion-web \| ClusterIP \| 2/2"
  conferir "restrito em orion-prod: eventos negados"                "$T" "Permissão negada para eventos"
  mostrar 13-falha-permissao-negada-orion-prod
else
  vermelho "kubeconfig restrito ausente: rode preparar-cenarios-de-falha.sh"
fi

# ---------------------------------------------------------------- RE-01
titulo "RE-01: exposição na rede avisa que não há autenticação"
if python3 - "$APP" > "$TMP/aviso.txt" 2>&1 <<'PY'
import subprocess, sys, time
p = subprocess.Popen([sys.executable, sys.argv[1], "--endereco", "0.0.0.0",
                      "--porta", "8788"], stderr=subprocess.PIPE, text=True)
time.sleep(3)
p.terminate()
sys.stdout.write(p.communicate()[1] or "")
PY
then
  conferir "aviso de ausência de autenticação" "$TMP/aviso.txt" "NÃO TEM AUTENTICAÇÃO"
  conferir "aviso nomeia o endereço"           "$TMP/aviso.txt" "não é loopback"
else
  vermelho "não foi possível testar a exposição"
fi

# ----------------------------------------------------------------
printf '\n=========================================\n'
printf 'ok: %d   falhou: %d\n' "$OK" "$FALHOU"
printf 'telas gravadas: %s (evidencias/telas/)\n' "$(ls "$TELAS"/*.txt 2>/dev/null | wc -l)"
printf '=========================================\n'
[ "$FALHOU" -eq 0 ] || exit 1
