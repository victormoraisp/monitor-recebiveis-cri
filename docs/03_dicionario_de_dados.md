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

## bronze.bcb_series_raw

Respostas brutas da API SGS do Banco Central. Uma linha por requisição; tabela append-only (cada execução grava um novo snapshot).

| Coluna | Tipo | Nulo | Descrição |
|---|---|---|---|
| `id` | bigint (identity) | não | Identificador da requisição |
| `codigo_serie` | integer | não | Código SGS (433, 12, 11, 192) |
| `nome_serie` | text | não | Nome descritivo da série |
| `data_inicial` | date | não | Início do filtro enviado à API |
| `data_final` | date | não | Fim do filtro enviado à API |
| `qtd_registros` | integer | não | Quantidade de pontos retornados |
| `payload` | jsonb | não | JSON da API, sem alteração (`[{"data": "dd/mm/aaaa", "valor": "x"}]`) |
| `carregado_em` | timestamptz | não | Data e hora da carga |

Script: [`sql/01_bronze/01_bcb_series_raw.sql`](../sql/01_bronze/01_bcb_series_raw.sql) · Ingestão: [`src/ingestao/bcb_sgs.py`](../src/ingestao/bcb_sgs.py)
