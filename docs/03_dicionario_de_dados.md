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
| `codigo_serie` | integer | não | Código SGS (433, 12, 11, 432, 192) |
| `nome_serie` | text | não | Nome descritivo da série |
| `data_inicial` | date | não | Início do filtro enviado à API |
| `data_final` | date | não | Fim do filtro enviado à API |
| `qtd_registros` | integer | não | Quantidade de pontos retornados |
| `payload` | jsonb | não | JSON da API, sem alteração (`[{"data": "dd/mm/aaaa", "valor": "x"}]`) |
| `carregado_em` | timestamptz | não | Data e hora da carga |

Script: [`sql/01_bronze/01_bcb_series_raw.sql`](../sql/01_bronze/01_bcb_series_raw.sql) · Ingestão: [`src/ingestao/bcb_sgs.py`](../src/ingestao/bcb_sgs.py)

## silver.series_bcb

Cadastro das séries do Banco Central usadas no projeto.

| Coluna | Tipo | Descrição |
|---|---|---|
| `codigo_serie` | integer (PK) | Código SGS |
| `indicador` | text (único) | IPCA, CDI, SELIC (efetiva), SELIC_META, INCC-M |
| `descricao` | text | Nome completo |
| `periodicidade` | text | `diaria` (dias úteis), `diaria_corrida` (inclui fins de semana) ou `mensal` |
| `unidade` | text | `% a.d.`, `% a.m.` ou `% a.a.` |

## silver.indicadores

Uma linha por série e data, tipada e sem duplicidade.

| Coluna | Tipo | Descrição |
|---|---|---|
| `codigo_serie` | integer (PK, FK) | Código SGS |
| `data` | date (PK) | Data de referência (séries mensais: dia 1) |
| `valor` | numeric(14,6) | Valor publicado (unidade em `series_bcb`) |
| `id_carga_bronze` | bigint | `id` da linha de origem em `bronze.bcb_series_raw` |
| `atualizado_em` | timestamptz | Última atualização |

**Carga:** `select silver.atualizar_indicadores();` — upsert a partir da bronze; em caso de dados repetidos, vale o snapshot mais recente.

Script: [`sql/02_silver/01_indicadores.sql`](../sql/02_silver/01_indicadores.sql)

## bronze.cvm_cri_geral / cvm_cri_creditos / cvm_cri_classe

Recorte do Informe Mensal de CRI da CVM. Todas as colunas de origem em texto (nome em minúsculas, igual ao CSV), mais:

| Coluna | Tipo | Descrição |
|---|---|---|
| `id` | bigint (identity) | Identificador da linha |
| `ano_arquivo` | integer | Ano do zip de origem (chave da recarga) |
| `carregado_em` | timestamptz | Data e hora da carga |

Colunas de origem por tabela: ver [`sql/01_bronze/02_cvm_cri.sql`](../sql/01_bronze/02_cvm_cri.sql). Significado oficial: dicionário de dados da CVM em https://dados.cvm.gov.br/dataset/securit-doc-inf_mensal_cri
