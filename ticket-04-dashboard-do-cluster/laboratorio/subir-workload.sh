#!/usr/bin/env bash
# Sobe no cluster o workload de laboratório do Ticket 04, em duas partes:
#
#   PARTE A: os dois projetos cujos manifests a skill do Ticket 01 gerou, SADIOS.
#     kube-news  (cliente nyx)   -> namespace nyx-dev
#     fake-shop  (cliente orion) -> namespace orion-prod
#
#   PARTE B: os três chamados do Ticket 02, QUEBRADOS de propósito.
#     nyx-prod   CrashLoopBackOff + OOMKilled      (limite de memória apertado)
#     orion-stg  ImagePullBackOff                   (tag que não existe)
#     nyx-stg    Service sem endpoint               (selector não casa)
#
# A tela precisa dos dois: um retrato só de coisa quebrada não mostra como fica um
# namespace sadio, e um só de coisa sadia não mostra o que o plantão precisa ver.
#
# O QUE É SUBSTITUÍDO NO APPLY (Parte A), E POR QUÊ
# -------------------------------------------------
# Os manifests do Ticket 01 apontam para `registry.metacortex.io`, porque a regra 3.7 do
# padrão da casa exige registry interno, e trazem a senha do banco como placeholder vazio,
# porque a regra 3.3 proíbe senha em manifesto. O registry é da ficção do desafio e não
# existe, e o cofre também não.
#
# Então os manifests são RENDERIZADOS antes do apply: a imagem vira a pública equivalente e
# a senha de laboratório entra no Secret. Só isso muda, e só no que vai para o cluster; o
# arquivo versionado continua sendo o que passa nas 19 regras. Consequências:
#
#   1. a regra 3.7 fica satisfeita no ARTEFATO e insatisfeita no CLUSTER. É a diferença
#      entre o que a skill do Ticket 01 julga (arquivo) e o que a skill do Ticket 02 vê
#      (estado). As duas estão certas, sobre coisas diferentes.
#   2. o dashboard vai mostrar a imagem real, `fabricioveronez/...`, e não a do manifesto.
#      Isso é correto: ele lê o cluster.
#
# A ORDEM É A DE UM DEPLOY, NÃO A DOS ARQUIVOS
# --------------------------------------------
#   banco -> migração (Job) -> aplicação
# É o que o DECISOES.md do Ticket 01 registra como dívida de produção ("hook de
# pré-deploy"). Aplicado tudo junto, o fake-shop sobe antes de a tabela `products` existir,
# a readiness (`GET /`) responde 500, e a tela de um namespace sadio abre cheia de Warning.
#
# A versão anterior aplicava o manifesto cru e trocava a imagem depois, com `set image`.
# Duas falhas, as duas medidas no laboratório:
#   - o Job de migração era apagado e NÃO era recriado: a tabela `products` nunca existia,
#     `GET /` respondia 500 e o orion-web nunca ficava pronto. A revisão do desafio pegou.
#   - numa reexecução, o apply devolvia a imagem do registry que não existe. Os dois
#     Postgres têm `strategy: Recreate` e dados em `emptyDir`: eram derrubados, voltavam
#     VAZIOS, e a aplicação caía em 500 até a migração rodar de novo.
# Com a renderização, reaplicar não muda nada no cluster. Registro em ../curadoria.md,
# "Rodada 2".
set -euo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
T01="$AQUI/../../ticket-01-padrao-de-manifests/manifests"
T02="$AQUI/../../ticket-02-triagem-no-cluster/chamados"
export IMAGEM_FAKE_SHOP="${IMAGEM_FAKE_SHOP:-fabricioveronez/fake-shop:v26}"
export IMAGEM_KUBE_NEWS="${IMAGEM_KUBE_NEWS:-fabricioveronez/kube-news:v1}"
export IMAGEM_POSTGRES="${IMAGEM_POSTGRES:-postgres:16-alpine}"
# Senhas de LABORATÓRIO: os dados do desafio são fictícios. Em produção vêm do cofre.
export SENHA_NYX_DB="${SENHA_NYX_DB:-Pg#123}"
export SENHA_ORION_DB="${SENHA_ORION_DB:-Pg1234}"

# Trava de contexto: este script cria namespaces, Secrets com senha e workload no contexto
# CORRENTE do kubeconfig. A estação de quem opera tem contextos de produção ao lado do
# laboratório (o kubeconfig de exemplo do próprio ticket tem lattice-prod), e
# `k3d cluster create` troca o contexto corrente sem perguntar. Só segue sozinho em
# cluster local conhecido.
CTX="$(kubectl config current-context 2>/dev/null || true)"
case "$CTX" in
  k3d-*|kind-*|minikube|docker-desktop|rancher-desktop) ;;
  *)
    if [ -z "$CTX" ] || [ "${PERMITIR_CONTEXTO:-}" != "$CTX" ]; then
      echo "recusado: o contexto corrente '${CTX:-(nenhum)}' não é um cluster local de laboratório." >&2
      [ -n "$CTX" ] && echo "para rodar assim mesmo: PERMITIR_CONTEXTO='$CTX' $0" >&2
      exit 2
    fi ;;
esac

# renderizar <manifesto> <filtro>
#   filtro: tudo | apenas=Kind[,Kind] | exceto=Kind[,Kind]
# Imprime o YAML pronto para o apply em stdout, e o que foi trocado em stderr.
renderizar() {
  python3 - "$1" "$2" <<'PY'
import os, sys, yaml
arquivo, filtro = sys.argv[1], sys.argv[2]
IMAGENS = {   # prefixo no manifesto -> imagem pública equivalente
    "registry.metacortex.io/nyx/kube-news:":   os.environ["IMAGEM_KUBE_NEWS"],
    "registry.metacortex.io/orion/fake-shop:": os.environ["IMAGEM_FAKE_SHOP"],
    "registry.metacortex.io/base/postgres:":   os.environ["IMAGEM_POSTGRES"],
}
SENHAS = {"nyx-db": os.environ["SENHA_NYX_DB"], "orion-db": os.environ["SENHA_ORION_DB"]}

docs = [d for d in yaml.safe_load_all(open(arquivo, encoding="utf-8")) if d]
if filtro != "tudo":
    modo, _, tipos = filtro.partition("=")
    tipos = set(tipos.split(","))
    docs = [d for d in docs if (d.get("kind") in tipos) == (modo == "apenas")]

for d in docs:
    alvo = f'{d["kind"]}/{d["metadata"]["name"]}'
    if d["kind"] == "Secret":
        for chave, valor in (d.get("stringData") or {}).items():
            if valor == "":
                nome = d["metadata"]["name"]
                if nome not in SENHAS:
                    sys.exit(f"erro: {alvo} tem placeholder vazio e nenhuma senha de laboratório")
                d["stringData"][chave] = SENHAS[nome]
                print(f"    {alvo}: '{chave}' preenchida com a senha de laboratório",
                      file=sys.stderr)
    spec = ((d.get("spec") or {}).get("template") or {}).get("spec") or {}
    for c in (spec.get("containers") or []) + (spec.get("initContainers") or []):
        for prefixo, imagem in IMAGENS.items():
            if c["image"].startswith(prefixo):
                print(f"    {alvo} [{c['name']}]: {c['image']} -> {imagem}", file=sys.stderr)
                c["image"] = imagem
                break
        # Imagem do registry fictício sem equivalente mapeado viraria ImagePullBackOff
        # silencioso. Melhor parar aqui, dizendo qual.
        if c["image"].startswith("registry.metacortex.io/"):
            sys.exit(f"erro: {alvo} [{c['name']}] usa {c['image']}, sem imagem de laboratório mapeada")
if not docs:
    sys.exit(f"erro: o filtro '{filtro}' não deixou nenhum objeto de {arquivo}")
print(yaml.safe_dump_all(docs, sort_keys=False, allow_unicode=True))
PY
}

aplicar() {   # aplicar <manifesto> [filtro]
  printf '  %s%s\n' "${1#"$T01"/}" "${2:+ ($2)}"
  renderizar "$1" "${2:-tudo}" | kubectl apply -f - | sed 's/^/    apply: /'
}

pronto() {    # pronto <namespace> <deployment>   (não aborta: o estado no fim mostra o porquê)
  if kubectl -n "$1" rollout status "deploy/$2" --timeout=300s >/dev/null 2>&1; then
    printf '  %-26s pronto\n' "$1/$2"
  else
    printf '  %-26s NAO ficou pronto em 300s\n' "$1/$2"
  fi
}

echo "contexto corrente: $CTX"

echo
echo "=== PARTE A: projetos sadios, dos manifests do Ticket 01 ==="

echo "--- A1. namespace, Secret, ServiceAccount, Service: tudo menos o workload da aplicacao ---"
aplicar "$T01/kube-news/nyx-dev.yaml"     exceto=Deployment
aplicar "$T01/fake-shop/orion-prod.yaml"  exceto=Deployment,Job

echo "--- A2. os bancos, e esperar ficarem prontos ---"
aplicar "$T01/kube-news/nyx-dev-postgres.yaml"
aplicar "$T01/fake-shop/orion-prod-postgres.yaml"
pronto nyx-dev nyx-postgres
pronto orion-prod orion-postgres

echo "--- A3. a migracao do fake-shop, antes da aplicacao ---"
# O Job é recriado a cada execução, de propósito. O banco é `emptyDir`: se o pod do
# Postgres foi recriado por qualquer motivo, ele está vazio e a migração precisa rodar de
# novo. Contra um banco já migrado, `flask db upgrade` não faz nada. E o template de Job é
# imutável: atualizar no lugar não é opção.
kubectl -n orion-prod delete job orion-web-migracao --ignore-not-found --wait=true >/dev/null
aplicar "$T01/fake-shop/orion-prod.yaml" apenas=Job
if kubectl -n orion-prod wait --for=condition=complete job/orion-web-migracao --timeout=300s >/dev/null 2>&1; then
  n="$(kubectl -n orion-prod logs job/orion-web-migracao 2>/dev/null | grep -c 'Running upgrade' || true)"
  echo "  migracao concluida: $n upgrade(s) do alembic (0 = o banco ja estava na ultima versao)"
  echo "  tabelas no banco: $(kubectl -n orion-prod exec deploy/orion-postgres -- psql -U ecommerce -d ecommerce -Atc \
    "select string_agg(tablename, ' ' order by tablename) from pg_tables where schemaname='public'" 2>/dev/null)"
else
  echo "  ERRO: o Job nao concluiu em 300s. Ultimas linhas do log:"
  kubectl -n orion-prod logs job/orion-web-migracao --tail=5 2>&1 | sed 's/^/    /'
  exit 1
fi

echo "--- A4. as aplicacoes, com banco pronto e schema migrado ---"
aplicar "$T01/kube-news/nyx-dev.yaml"     apenas=Deployment
aplicar "$T01/fake-shop/orion-prod.yaml"  apenas=Deployment
pronto nyx-dev nyx-api
pronto orion-prod orion-web

echo
echo "=== PARTE B: os tres chamados do Ticket 02, quebrados de proposito ==="
for f in chamado-01-nyx-prod chamado-02-orion-stg chamado-03-nyx-stg; do
  printf '  %s\n' "$f"
  kubectl apply -f "$T02/$f.yaml" | sed 's/^/    apply: /'
done
echo "  os defeitos levam alguns minutos para se manifestar (CrashLoopBackOff, ImagePullBackOff)"

echo
echo "=== estado ==="
for ns in nyx-dev orion-prod nyx-prod orion-stg nyx-stg; do
  printf '\n  --- %s ---\n' "$ns"
  kubectl -n "$ns" get deploy,job,pod,svc,endpointslice 2>&1 | sed 's/  */ /g' | sed 's/^/  /'
done
echo
echo "Workload no ar. O dashboard le o CONTEXTO CORRENTE do kubeconfig: $CTX"
