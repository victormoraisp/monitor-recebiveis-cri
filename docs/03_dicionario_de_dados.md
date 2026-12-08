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

## silver.cri_informe

1 linha por certificado e mês (versão mais recente). Origem: `bronze.cvm_cri_geral` + `bronze.cvm_cri_creditos`.

| Grupo | Colunas | Tipo |
|---|---|---|
| Chave | `cnpj_emissora`, `codigo_certificado`, `data_referencia` | text, text, date |
| Emissão | `versao`, `data_entrega`, `companhia_emissora`, `numero_emissao`, `nome_emissao`, `quantidade_series`, `data_emissao`, `agente_fiduciario` | diversos |
| Lastro e risco | `tipo_lastro`, `detalhamento_lastro`, `sobrecolateralizacao`, `tipo_retencao_risco`, `agencia_classificadora`, `concentracao` | text |
| Valores | `patrimonio_liquido`, `parcelas_atraso` | numeric |
| Natureza do crédito | `creditos_natureza_economica` (total), `creditos_incorporacao_imobiliaria`, `creditos_aquisicao_imoveis`, `creditos_alugueis`, `creditos_loteamento`, `creditos_multipropriedade`, `creditos_home_equity`, `creditos_outros` | numeric (R$) |
| Aging a vencer | `a_vencer` e faixas `_ate30dias` … `_acima361dias` | numeric (R$) |
| Aging não pagos | `nao_pagos` e faixas `_ate30dias` … `_acima361dias` | numeric (R$) |
| Pré-pagamento e concentração | `pre_pagamentos`, `pre_pagamento_lastro`, `duration_carteira`, `maior_devedor`, `cinco_maiores_devedores` | numeric |

## silver.cri_serie

1 linha por série/classe e mês. Origem: `bronze.cvm_cri_classe`.

| Coluna | Tipo | Descrição |
|---|---|---|
| `cnpj_emissora`, `codigo_certificado`, `data_referencia`, `classe`, `numero_serie`, `codigo_cetip` | PK | `codigo_cetip` = '' quando ausente |
| `codigo_isin`, `tipo_oferta`, `pagamento_periodicidade`, `classificacao_risco` | text | Cadastro da série |
| `data_vencimento` | date | Vencimento da série |
| `situacao` / `em_atraso` | text / boolean | Adimplente ou em atraso |
| `taxa_juros_texto` | text | Texto original da CVM |
| `indexador` | text | IPCA, CDI, IGP-M, INCC, TR, PRE, NAO_INFORMADO (só a taxa, sem indexador) ou OUTRO (não reconhecido) |
| `percentual_cdi` | numeric | % do CDI (só indexador CDI) |
| `spread_aa` | numeric | Spread % a.a. sobre o indexador (ou taxa pré) |
| `taxa_valida` | boolean | Taxa lida corretamente: indexador reconhecido e spread entre 0 e 100% a.a. Para taxa de mercado, filtrar também `classe = 'Sênior'` |
| `total_integralizado`, `quantidade_certificados`, `valor_certificados`, `rendimentos`, `amortizacoes`, `rentabilidade` | numeric | Valores da série no mês (`valor_certificados` = saldo) |
| `qtd_linhas_origem` | integer | Linhas na bronze para a mesma série/mês (> 1 = duplicidade resolvida) |

**Carga:** `select silver.atualizar_cri();` · Script: [`sql/02_silver/03_cri.sql`](../sql/02_silver/03_cri.sql)

## bronze.carteira_contratos_raw

Contratos de pró-soluto sintéticos. Gerador: [`src/geracao/carteira_sintetica.py`](../src/geracao/carteira_sintetica.py).

| Coluna | Tipo | Descrição |
|---|---|---|
| `id_contrato` (PK), `id_cliente` | integer | Identificadores |
| `empreendimento`, `cidade`, `uf` | text | Empreendimento fictício |
| `data_lancamento`, `data_entrega_chaves`, `data_venda` | date | Datas do empreendimento e da venda |
| `valor_imovel`, `valor_pro_soluto` | numeric | Valores do contrato |
| `qtd_parcelas` | integer | 36, 48 ou 60 |
| `perfil_risco` | text | bom, medio, ruim (parâmetro da simulação; não usar como variável explicativa "real") |
| `renda_familiar` | numeric | Renda declarada |
| `status_contrato` | text | ativo, quitado, distratado |
| `data_quitacao`, `data_distrato` | date | Eventos de encerramento |
| `data_base`, `semente` | date, integer | Posição da carteira e semente da geração |

## bronze.carteira_parcelas_raw

| Coluna | Tipo | Descrição |
|---|---|---|
| `id_contrato`, `numero_parcela` | PK | |
| `data_vencimento` | date | Vencimento |
| `indice_correcao` | text | INCC (antes das chaves) ou IPCA (depois) |
| `valor_original`, `fator_correcao`, `valor_corrigido` | numeric | Valor nominal, fator acumulado e valor corrigido |
| `data_pagamento`, `valor_pago` | date, numeric | Pagamento (com multa e juros se em atraso) |
| `status` | text | paga, paga_em_atraso, antecipada, vencida, a_vencer, cancelada |
| `data_base` | date | Posição da carteira |

## silver.carteira_contratos

Contratos da bronze (sem `perfil_risco`, ver D38) mais:

| Coluna | Tipo | Descrição |
|---|---|---|
| `safra` | date | Mês da venda |
| `pct_pro_soluto` | numeric | Pró-soluto / valor do imóvel |
| `comprometimento_renda` | numeric | Parcela original / renda familiar |
| `fase_obra` | text | `obra` (chaves após a data-base) ou `pos_chaves` |

## silver.carteira_parcelas

Parcelas da bronze mais:

| Coluna | Tipo | Descrição |
|---|---|---|
| `mes_vencimento`, `mes_pagamento` | date | Mês de vencimento e de pagamento |
| `encargos_atraso` | numeric | Multa + juros pagos (valor pago − valor corrigido) |
| `dias_atraso` | integer | Pagas: dias entre vencimento e pagamento; vencidas: dias até a data-base |
| `faixa_aging` | text | Só vencidas: 1-30, 31-60, 61-90, 91-180, 181-360, >360 |
| `em_aberto` | boolean | Vencida ou a vencer na data-base |

**Carga:** `select silver.atualizar_carteira();` · Script: [`sql/02_silver/05_carteira.sql`](../sql/02_silver/05_carteira.sql)

## Camada gold

| Objeto | Granularidade | Principais colunas |
|---|---|---|
| `gold.vw_aging_carteira` | empreendimento × faixa de atraso | `saldo`, `parcelas`, `contratos`, `pct_pdd`, `pdd`, `ordem_faixa` |
| `gold.vw_kpis_carteira` | 1 linha (data-base) | `saldo_aberto`, `saldo_vencido`, `pct_vencido`, `saldo_over90`, `pct_over90`, `pdd`, `pct_pdd`, `taxa_distrato` |
| `gold.vw_inadimplencia_safra` | safra × mês de vida | `valor_safra`, `saldo_over90`, `pct_over90` (estoque), `saldo_ever90`, `pct_ever90` (acumulado) |
| `gold.vw_curva_recebimento` | mês | `tipo` (realizado/projetado), `valor_previsto`, `valor_recebido` (em dia/atraso/antecipado), `valor_a_vencer`, `valor_projetado`, `taxa_recebimento` |
| `gold.vw_painel_cri` | mês × classe × indexador | `series`, `saldo`, `saldo_em_atraso`, `pct_saldo_em_atraso`, `spread_mediano`, `spread_p25`, `spread_p75`, `spread_ponderado` |
| `gold.vw_cri_lastro` | mês | créditos por natureza, `a_vencer`, `nao_pagos`, `pct_nao_pagos`, faixas de não pagos, `pre_pagamentos` |
| `gold.vw_cri_inadimplencia_lastro` | mês × lastro predominante | `informes`, `carteira_total`, `nao_pagos`, `nao_pagos_over90`, `pct_nao_pagos`, `pct_over90` |
| `gold.vw_referencia_captacao` | indexador (IPCA, CDI) | `spread_p25/mediano/p75` de CRI sênior, `indexador_aa`, `custo_total_aa_mediano` |
| `gold.premissa_pdd` | faixa de atraso | `pct_pdd` |

**Atualização:** `select gold.atualizar();` (ou `python -m src.pipeline gold`). As três visões pesadas são materialized views `gold.mv_*`, lidas pelas views `gold.vw_*` de mesmo nome (D49).
