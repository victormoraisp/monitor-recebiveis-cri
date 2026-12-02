# Dicionário de dados

## bronze.etl_log

Registro de cada execução de carga, para rastreabilidade e auditoria.

| Coluna | Tipo | Nulo | Descrição |
|---|---|---|---|
| `id` | bigint (identity) | não | Identificador da execução |
| `fonte` | text | não | Origem dos dados (`bcb_sgs`, `cvm_cri`, `carteira_sintetica`) |
| `tabela_destino` | text | não | Tabela que recebeu a carga |
| `linhas` | integer | sim | Quantidade de linhas carregadas |
| `status` | text | não | `sucesso` ou `erro` |
| `mensagem` | text | sim | Detalhe do erro ou observação |
| `executado_em` | timestamptz | não | Data e hora da execução (padrão `now()`) |

Script: [`sql/00_setup/01_schemas.sql`](../sql/00_setup/01_schemas.sql)
