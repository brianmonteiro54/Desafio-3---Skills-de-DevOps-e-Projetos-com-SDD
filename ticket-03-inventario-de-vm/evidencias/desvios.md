# Inventário de roster-desvios (127.0.0.1)
Coletado em 2026-12-18 19:44:30 UTC · baseline 1

## Desvios

| Severidade | Regra | Esperado | Encontrado |
|---|---|---|---|
| crítico | chaves_ssh.emitidas_por | metacortex-platform | 2 chave(s); fora do emissor: jdoe@laptop-pessoal |
| crítico | portas_em_escuta.publicas_permitidas | [22] | publicas nao permitidas: [111, 9100] |
| crítico | portas_em_escuta.somente_rede_interna | [9100] | 9100 em * |
| crítico | swap.habilitado | False | True (4G) |
| alto | servicos.ativos | ['ssh', 'containerd', 'node_exporter', 'chrony'] | ausentes: chrony, containerd |
| alto | servicos.proibidos | ['telnet.socket', 'rpcbind.socket'] | ativos: rpcbind.socket |

## Não verificado

| Regra | Motivo |
|---|---|
| ssh.login_de_root | exige privilegio que o usuario da coleta nao tem |

## Conforme

kernel.versao_minima · ntp.sincronizado · so.distribuicao · so.versao_minima

