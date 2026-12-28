#!/usr/bin/env bash
# Captura em PNG a tela REAL do cluster-retrato em cada cenário que o validar.sh confere.
#
# Para cada cenário: sobe o servidor HTTP da aplicação com o kubeconfig do cenário, e um
# navegador headless abre a URL e fotografa. Não é mockup nem HTML salvo: é o que a
# aplicação serviu naquele instante. Os nomes espelham evidencias/telas/*.txt, que traz o
# texto das mesmas telas gravado pelo validar.sh.
#
# Pré-requisitos: subir-workload.sh e preparar-cenarios-de-falha.sh já rodados, e Edge ou
# Chrome. No WSL2 usa o msedge.exe do Windows, que alcança o localhost do WSL. O perfil do
# navegador é descartável, fica no temporário e é apagado no fim: o perfil de quem opera
# não é tocado.
#
# Saída: evidencias/capturas/*.png
set -uo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP="$AQUI/../cluster-retrato/cluster_retrato.py"
LAB="${LAB:-$HOME/desafio03-lab/t04}"
SAIDA="$(cd "$AQUI/.." && pwd)/evidencias/capturas"
PORTA="${PORTA:-8790}"
mkdir -p "$SAIDA"

# ------------------------------------------------------------------ navegador
NAVEGADOR="${NAVEGADOR:-}"
if [ -z "$NAVEGADOR" ]; then
  for c in "/mnt/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe" \
           "/mnt/c/Program Files/Google/Chrome/Application/chrome.exe" \
           "$(command -v chromium 2>/dev/null || true)" \
           "$(command -v google-chrome 2>/dev/null || true)"; do
    if [ -n "$c" ] && [ -x "$c" ]; then NAVEGADOR="$c"; break; fi
  done
fi
[ -n "$NAVEGADOR" ] || { echo "nenhum navegador headless encontrado; defina NAVEGADOR="; exit 2; }

# Navegador do Windows grava em caminho do Windows: o diretório de trabalho fica no
# temporário do usuário Windows e é passado ao navegador no formato dele.
if [[ "$NAVEGADOR" == /mnt/* ]]; then
  USUARIO_WIN="$(cd /mnt/c && cmd.exe /c 'echo %USERNAME%' 2>/dev/null | tr -d '\r')"
  TRABALHO="/mnt/c/Users/$USUARIO_WIN/AppData/Local/Temp/cluster-retrato-capturas"
  mkdir -p "$TRABALHO"
  TRABALHO_NAV="$(wslpath -w "$TRABALHO")"; SEP='\'
else
  TRABALHO="$(mktemp -d)"; TRABALHO_NAV="$TRABALHO"; SEP='/'
fi
trap 'rm -rf "$TRABALHO" 2>/dev/null' EXIT

# ------------------------------------------------------------------ altura
# O modo headless fotografa só a janela, não a página inteira. A altura é estimada do
# próprio HTML servido (linhas de tabela, seções, notas, blocos de erro), com folga: sobra
# de branco no rodapé é aceitável, tabela cortada não é.
altura_da_pagina() {   # altura_da_pagina <query>
  python3 - "$PORTA" "$1" <<'PY'
import html, re, sys, urllib.request
porta, query = sys.argv[1], sys.argv[2]
try:
    with urllib.request.urlopen(f"http://127.0.0.1:{porta}/{query}", timeout=120) as r:
        t = r.read().decode("utf-8", "replace")
except Exception:
    print(900); sys.exit()
t = re.sub(r"<style.*?</style>", "", t, flags=re.S)
linhas = re.findall(r"<tr.*?</tr>", t, flags=re.S)
extra = 0
for tr in linhas:
    txt = " ".join(html.unescape(re.sub(r"<[^>]+>", " ", tr)).split())
    extra += max(0, len(txt) - 120) // 80
secoes = len(re.findall(r"<h2", t))
notas = len(re.findall(r"class=.?nota", t))
pre = sum(p.count("\n") + 1 for p in re.findall(r"<pre>(.*?)</pre>", t, flags=re.S))
altura = 240 + len(linhas) * 42 + extra * 22 + secoes * 66 + notas * 95 + pre * 24 + 100
print(max(600, min(altura, 9000)))
PY
}

# ------------------------------------------------------------------ captura
FALHAS=0
capturar() {   # capturar <nome> <kubeconfig|""> <query>
  local nome="$1" kc="$2" query="$3" srv altura
  ( if [ -n "$kc" ]; then export KUBECONFIG="$kc"; fi
    exec python3 "$APP" --porta "$PORTA" --teto-externo 8 --teto-requisicao 4 ) >/dev/null 2>&1 &
  srv=$!
  # A subida já consulta o cluster (contexto, fonte de endpoints, versão). Com o IP não
  # roteável cada consulta estoura o teto, então a porta demora a abrir.
  for _ in $(seq 1 120); do
    ss -ltn 2>/dev/null | grep -q "127.0.0.1:$PORTA " && break; sleep 0.5
  done
  altura="$(altura_da_pagina "$query")"
  rm -f "$TRABALHO/$nome.png"
  timeout 180 "$NAVEGADOR" --headless=new --disable-gpu --hide-scrollbars --no-first-run \
      --disable-extensions --force-device-scale-factor=1 \
      --user-data-dir="${TRABALHO_NAV}${SEP}perfil" --window-size="1400,$altura" \
      --screenshot="${TRABALHO_NAV}${SEP}${nome}.png" "http://localhost:$PORTA/$query" \
      >/dev/null 2>&1
  kill "$srv" 2>/dev/null; wait "$srv" 2>/dev/null
  if [ -s "$TRABALHO/$nome.png" ]; then
    cp "$TRABALHO/$nome.png" "$SAIDA/$nome.png"
    printf '  %-46s 1400x%-5s %s\n' "$nome.png" "$altura" "/$query"
  else
    printf '  %-46s FALHOU\n' "$nome.png"; FALHAS=$((FALHAS+1))
  fi
}

echo "contexto corrente: $(kubectl config current-context)   navegador: $(basename "$NAVEGADOR")"
echo "== visão geral e os dois projetos do Ticket 01, sadios =="
capturar 00-visao-geral                  ""  ""
capturar 02-nyx-dev                      ""  "?ns=nyx-dev"
capturar 03-orion-prod                   ""  "?ns=orion-prod"
echo "== os três chamados do Ticket 02, quebrados de propósito =="
capturar 01-nyx-prod                     ""  "?ns=nyx-prod"
capturar 04-nyx-prod-busca-api-http      ""  "?ns=nyx-prod&q=api"
capturar 05-nyx-stg                      ""  "?ns=nyx-stg"
capturar 06-orion-stg                    ""  "?ns=orion-stg"
echo "== falha 1: o cluster não responde =="
capturar 10-falha-cluster-fora           "$LAB/kubeconfig-fora.yaml"       "?ns=orion-prod"
capturar 10-falha-cluster-blackhole      "$LAB/kubeconfig-blackhole.yaml"  "?ns=orion-prod"
echo "== falha 2: credencial expirada ou rejeitada =="
for caso in token-invalido token-expirado cert-expirado exec-falha exec-ausente; do
  capturar "11-falha-credencial-$caso"   "$LAB/kubeconfig-$caso.yaml"      "?ns=orion-prod"
done
echo "== falha 3: permissão negada para um tipo, o resto acessível =="
capturar 12-falha-permissao-negada-nyx-prod   "$LAB/kubeconfig-restrito.yaml" "?ns=nyx-prod"
capturar 13-falha-permissao-negada-orion-prod "$LAB/kubeconfig-restrito.yaml" "?ns=orion-prod"

echo
echo "capturas em $SAIDA: $(ls "$SAIDA"/*.png 2>/dev/null | wc -l), falhas: $FALHAS"
[ "$FALHAS" -eq 0 ]
