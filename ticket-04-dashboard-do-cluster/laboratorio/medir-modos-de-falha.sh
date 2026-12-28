#!/usr/bin/env bash
# Mede os nove modos de falha de acesso ao cluster: o código de saída do kubectl, o tempo,
# a primeira linha útil do stderr e o rótulo que a aplicação dá a cada um.
#
# É a medição que sustenta a tabela do TRD (docs/02-trd.md, "Etapa 2: classificar a falha")
# e o ADR-002. Os três cenários do RF-04 usam oito destes modos; o nono, CA errada, fica fora
# do RF-04 e tem rótulo próprio na aplicação.
#
# Pré-requisito: preparar-cenarios-de-falha.sh (gera os kubeconfigs em ~/desafio03-lab/t04).
# Saída: evidencias/modos-de-falha.txt
set -uo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB="${LAB:-$HOME/desafio03-lab/t04}"
SAIDA="$AQUI/../evidencias/modos-de-falha.txt"

python3 - "$AQUI/../cluster-retrato" "$LAB" <<'PY' | tee "$SAIDA"
import json, os, subprocess, sys, time
from datetime import datetime

sys.path.insert(0, sys.argv[1])
from cluster_retrato import classificar, limpar_ruido   # o mesmo código que a tela usa

LAB = sys.argv[2]
LER_NAMESPACES = ["get", "namespaces", "-o", "name"]
MODOS = (   # na ordem da tabela do TRD
    ("porta fechada",                   "kubeconfig-fora.yaml",           LER_NAMESPACES),
    ("IP não roteável",                 "kubeconfig-blackhole.yaml",      LER_NAMESPACES),
    ("CA errada",                       "kubeconfig-ca-errada.yaml",      LER_NAMESPACES),
    ("token inválido",                  "kubeconfig-token-invalido.yaml", LER_NAMESPACES),
    ("token expirado",                  "kubeconfig-token-expirado.yaml", LER_NAMESPACES),
    ("certificado de cliente expirado", "kubeconfig-cert-expirado.yaml",  LER_NAMESPACES),
    ("exec plugin ausente",             "kubeconfig-exec-ausente.yaml",   LER_NAMESPACES),
    ("exec plugin falhou",              "kubeconfig-exec-falha.yaml",     LER_NAMESPACES),
    # permissão negada é local a um tipo: a leitura de namespaces funciona, a de eventos não
    ("permissão negada num tipo",       "kubeconfig-restrito.yaml",
     ["get", "events", "-n", "nyx-prod", "-o", "name"]),
)

def versao(chave, env=None):
    try:
        p = subprocess.run(["kubectl", "version", "-o", "json", "--request-timeout=5s"],
                           capture_output=True, text=True, timeout=30, env=env)
        return json.loads(p.stdout or "{}").get(chave, {}).get("gitVersion", "?")
    except Exception:                                    # noqa: BLE001
        return "?"

base = dict(os.environ, KUBECONFIG=os.path.join(LAB, "kubeconfig-base.yaml"))
print(f"Medição dos modos de falha: kubectl {versao('clientVersion')}, "
      f"servidor {versao('serverVersion', base)}")
print(f"data: {datetime.now().astimezone().isoformat(timespec='seconds')}")
print("comando: kubectl --request-timeout=5s <leitura>, com o kubeconfig de cada cenário")
print()
print(f"{'MODO':33} {'EXIT':5} {'TEMPO':>6}  {'RÓTULO NA APLICAÇÃO':22} PRIMEIRA LINHA ÚTIL DO STDERR")
print(f"{'----':33} {'----':5} {'-----':>6}  {'-------------------':22} -----------------------------")
for modo, arquivo, leitura in MODOS:
    caminho = os.path.join(LAB, arquivo)
    if not os.path.isfile(caminho):
        print(f"{modo:33} {'-':5} {'-':>6}  {'-':22} kubeconfig ausente: rode preparar-cenarios-de-falha.sh")
        continue
    env = dict(os.environ, KUBECONFIG=caminho)
    inicio = time.monotonic()
    try:
        p = subprocess.run(["kubectl", "--request-timeout=5s", *leitura],
                           capture_output=True, text=True, timeout=90, env=env)
        codigo, erro = str(p.returncode), p.stderr
    except subprocess.TimeoutExpired:
        codigo, erro = "estouro", "(passou de 90 s sem responder)"
    tempo = f"{time.monotonic() - inicio:.1f}s"
    limpo = limpar_ruido(erro)
    linha = limpo.splitlines()[0] if limpo else "(stderr vazio)"
    print(f"{modo:33} {codigo:5} {tempo:>6}  {classificar(erro).rotulo:22} {linha}")
PY
