# Diário de bordo

Registro cronológico da construção do projeto, com comandos executados, resultados e problemas resolvidos.

---

## 01/12/2026 — Passo 1: contas e repositório

- Contas criadas: GitHub e Supabase.
- Repositório: `victormoraisp/monitor-recebiveis-cri` (público).
- Projeto Supabase: `monitor-recebiveis`.

## 01/12/2026 — Passo 2: camadas no Supabase

**Script executado** no SQL Editor: [`sql/00_setup/01_schemas.sql`](../sql/00_setup/01_schemas.sql)

**Ocorrências:**

1. **Aviso de RLS** ao criar `bronze.etl_log`.
   - Decisão: executar habilitando RLS (ver D3 em [decisões](04_decisoes.md)).
   - Script atualizado para já incluir `alter table ... enable row level security`.
2. **Erro no painel do Supabase** (`Failed to execute 'removeChild' on 'Node'`).
   - Causa: tradução automática do Chrome no painel.
   - Solução: desativar a tradução para o site do Supabase e recarregar a página.

**Verificação:** [`sql/99_checks/01_verificacao_camadas.sql`](../sql/99_checks/01_verificacao_camadas.sql)

```
| schema_name |
| ----------- |
| bronze      |
| gold        |
| silver      |
```

## 01/12/2026 — Passo 3: ambiente local

- Estrutura inicial publicada no GitHub e clonada localmente.
- Python: **3.14.10**.

**Ocorrências:**

1. `Activate.ps1` bloqueado pela política de execução do PowerShell.
   - Solução: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`.

2. Ao atualizar o repositório (`git pull`), o Windows não conseguiu remover a pasta `sql` por estar em uso (sincronização do OneDrive).
   - Solução: responder `n` ao Git; a atualização foi concluída normalmente.
   - Conta do OneDrive desvinculada para evitar novos bloqueios.
3. Ambiente virtual descartado: dependências instaladas no Python global (ver D8 em [decisões](04_decisoes.md)).

**Dependências:** instaladas com `python -m pip install -r requirements.txt` (psycopg2-binary 2.9.13 com suporte ao Python 3.14).

**Teste de conexão** (Session pooler): `python src/test_conexao.py`

```
  schema_name
0      bronze
1        gold
2      silver
Conexão OK
```

✅ Passo concluído.

## 01/12/2026 — Passo 4: ingestão do Banco Central (bronze)

- Tabela: [`sql/01_bronze/01_bcb_series_raw.sql`](../sql/01_bronze/01_bcb_series_raw.sql)
- Script: [`src/ingestao/bcb_sgs.py`](../src/ingestao/bcb_sgs.py)
- Conferência: [`sql/99_checks/02_bronze_bcb.sql`](../sql/99_checks/02_bronze_bcb.sql)
- `src/db.py` ganhou a função `registrar_log`, usada por todas as cargas.

**Tabela criada** no SQL Editor: `Success. No rows returned`.

**Ocorrência:** novo bloqueio de pasta no `git pull` (`sql/01_bronze`, em uso pelo VS Code). Solução: responder `n`; atualização concluída.

**Primeira carga:** `python -m src.ingestao.bcb_sgs`

```
[OK]    433 | IPCA - variação % mensal       |    94 registros
[OK]     12 | CDI - % ao dia                 |  1987 registros
[OK]     11 | Selic - % ao dia               |  1988 registros
[OK]    192 | INCC-M - variação % mensal     |    94 registros
```

- Séries mensais: 94 meses (jan/2019 a out/2026).
- CDI com 1 registro a menos que a Selic: diferença de data de divulgação; a silver vai alinhar as datas.

**Conferência no Supabase** ([`sql/99_checks/02_bronze_bcb.sql`](../sql/99_checks/02_bronze_bcb.sql)):

| codigo_serie | nome_serie | registros | inicio | fim |
|---|---|---|---|---|
| 11 | Selic - % ao dia | 1988 | 2019-01-01 | 2026-12-01 |
| 12 | CDI - % ao dia | 1987 | 2019-01-01 | 2026-12-01 |
| 192 | INCC-M - variação % mensal | 94 | 2019-01-01 | 2026-12-01 |
| 433 | IPCA - variação % mensal | 94 | 2019-01-01 | 2026-12-01 |

Valores mais recentes:

| codigo_serie | data | valor | leitura |
|---|---|---|---|
| 11 | 01/12/2026 | 0.050788 | Selic ≈ 13,65% a.a. |
| 12 | 30/11/2026 | 0.050788 | CDI = Selic → código validado |
| 192 | 01/10/2026 | 0.37 | INCC-M → código validado |
| 433 | 01/10/2026 | 0.14 | IPCA |

✅ Passo concluído.

## 01/12/2026 — Passo 5: silver dos indicadores

- Script: [`sql/02_silver/01_indicadores.sql`](../sql/02_silver/01_indicadores.sql)
- Testes de qualidade: [`sql/99_checks/03_silver_indicadores.sql`](../sql/99_checks/03_silver_indicadores.sql)

**Ocorrência:** `function silver.atualizar_indicadores() does not exist` — a chamada foi executada antes do script de criação. Solução: rodar o script completo (Ctrl+A → Ctrl+Enter, pois o botão do editor executa apenas o trecho selecionado) e depois a função.

**Carga bronze → silver:** `select silver.atualizar_indicadores();`

```
| atualizar_indicadores |
| --------------------- |
| 4163                  |
```

4.163 = 94 (IPCA) + 1.987 (CDI) + 1.988 (Selic) + 94 (INCC-M) → nenhum registro perdido na transformação.

**Testes de integridade** ([`sql/99_checks/03_silver_indicadores.sql`](../sql/99_checks/03_silver_indicadores.sql)) — todos aprovados:

| duplicados | valores_nulos | mensal_fora_dia_1 | diaria_em_fim_de_semana |
|---|---|---|---|
| 0 | 0 | 0 | 0 |

**Consistência CDI × Selic (% a.a., 252 d.u.):**

| mes | cdi_aa | selic_aa | diferenca_pp |
|---|---|---|---|
| 2026-11 | 13.65 | 13.65 | 0.000 |
| 2026-10 | 13.65 | 13.65 | 0.000 |
| 2026-09 | 13.78 | 13.78 | 0.000 |
| 2026-08 | 13.94 | 13.94 | 0.000 |
| 2026-07 | 14.15 | 14.15 | 0.000 |
| 2026-06 | 14.29 | 14.29 | 0.000 |

**Ponto de atenção:** no mercado, o CDI costuma ficar cerca de 0,10 p.p. abaixo da Selic. Diferença zero em todos os meses pede investigação do histórico completo antes de usar o CDI nos cálculos de captação.

**Investigação CDI × Selic efetiva por ano:**

| ano | dias | dias_com_diferenca | diferenca_media_pp |
|---|---|---|---|
| 2019 | 253 | 0 | 0.000 |
| 2020 | 251 | 0 | 0.000 |
| 2021 | 251 | 0 | 0.000 |
| 2022 | 251 | 0 | 0.000 |
| 2023 | 249 | 0 | 0.000 |
| 2024 | 253 | 0 | 0.000 |
| 2025 | 252 | 0 | 0.000 |
| 2026 | 227 | 0 | 0.000 |

**Conclusão:** o teste estava comparando a série errada. A série 11 é a **Selic efetiva (over)**, que anda junto com o CDI. A diferença de ~0,10 p.p. citada pelo mercado é entre o CDI e a **Selic meta** definida pelo Copom (SGS 432). O código 12 está correto.

**Ação:** inclusão da Selic meta (432) na ingestão e no cadastro (D15), com script incremental [`sql/02_silver/02_add_selic_meta.sql`](../sql/02_silver/02_add_selic_meta.sql).

**Segunda carga** (`python -m src.ingestao.bcb_sgs`):

```
[OK]    433 | IPCA - variação % mensal       |    94 registros
[OK]     12 | CDI - % ao dia                 |  1987 registros
[OK]     11 | Selic efetiva (over) - % ao dia |  1988 registros
[OK]    432 | Selic meta (Copom) - % ao ano  |  2892 registros
[OK]    192 | INCC-M - variação % mensal     |    94 registros
```

**Achado:** 2.892 registros na série 432 = todos os dias corridos do período. A Selic meta é publicada também em fins de semana. Solução: periodicidade `diaria_corrida` (D17), incluída no script `02_add_selic_meta.sql` antes da execução.

**Ocorrência:** novo bloqueio de pasta no `git pull` (`sql/02_silver`). Solução: responder `n`.

**Ocorrência:** a primeira execução de `atualizar_indicadores()` retornou 4.163 (sem a 432), porque a migração ainda não havia sido aplicada e a função só processa séries cadastradas em `series_bcb`. Nenhum dado perdido nem duplicado.

**Migração aplicada** (`02_add_selic_meta.sql`):

| codigo_serie | indicador | periodicidade | unidade |
|---|---|---|---|
| 11 | SELIC | diaria | % a.d. |
| 12 | CDI | diaria | % a.d. |
| 192 | INCC-M | mensal | % a.m. |
| 432 | SELIC_META | diaria_corrida | % a.a. |
| 433 | IPCA | mensal | % a.m. |

**Silver atualizada:** `select silver.atualizar_indicadores();` → **7.055** (4.163 + 2.892).

**Validação CDI × Selic meta (% a.a.):**

| ano | cdi_aa | selic_meta_aa | diferenca_pp |
|---|---|---|---|
| 2019 | 5.94 | 6.04 | -0.100 |
| 2020 | 2.77 | 2.87 | -0.100 |
| 2021 | 4.46 | 4.56 | -0.100 |
| 2022 | 12.45 | 12.55 | -0.100 |
| 2023 | 13.21 | 13.31 | -0.100 |
| 2024 | 10.83 | 10.93 | -0.100 |
| 2025 | 14.33 | 14.43 | -0.100 |
| 2026 | 14.28 | 14.38 | -0.100 |

Diferença de exatamente -0,10 p.p. em todos os anos → **código 12 (CDI) validado** contra a regra de mercado.

**Testes de integridade (com a série 432):** duplicados 0 · nulos 0 · mensal fora do dia 1: 0 · diária em fim de semana: 0.

✅ Passo concluído: silver dos indicadores validada.

## 01/12/2026 — Passo 6: Informe Mensal de CRI (CVM)

**Etapa 1 — exploração:** antes de criar a tabela bronze, um script baixa o zip de um ano e lista os CSVs, colunas, preenchimento e um exemplo de cada coluna.

- Script: [`src/ingestao/explorar_cvm_cri.py`](../src/ingestao/explorar_cvm_cri.py)

**Resultado da exploração (zip de 2025, 5,8 MB):** 11 arquivos CSV, separador `;`, codificação latin-1.

| Arquivo | Linhas | Colunas | Observação |
|---|---|---|---|
| `geral` | 26.691 | 44 | Identificação da emissão, securitizadora, lastro |
| `creditos` | 26.691 | 51 | Tipo de crédito, aging a vencer/não pagos, pré-pagamento, concentração |
| `classe` | 51.928 | 28 | Séries (sênior/subordinada), taxa, situação, saldo |
| `ativo_passivo` | 26.691 | 65 | Balanço do patrimônio separado; vários blocos vazios |
| `fluxo_caixa` | 26.691 | 21 | Recebimentos e pagamentos por classe |
| `desembolso` | 26.691 | 22 | Prazos de pagamento de despesas e investidores |
| `derivativos` | 26.691 | 20 | Quase tudo zerado |
| `cedente_devedor` | 39.073 | 7 | Percentual por cedente/devedor |
| `carteira` | 26.691 | 29 | **0% preenchido** em todas as colunas de valor |
| `carteira_modificacao` | 0 | 7 | Vazio |
| `responsavel` | 0 | 6 | Vazio |

**Achados:**
- Chave de cada informe: `CNPJ_Emissora` + `Codigo_Identificacao_Certificado` + `Data_Referencia` + `Versao`. A coluna `Versao` indica reenvios: a silver deve ficar só com a versão mais recente.
- O arquivo `carteira` parecia o natural para aging, mas está vazio; o aging está em `creditos` (`A_Vencer_*` e `Nao_Pagos_*`).
- `creditos` separa o lastro por natureza (incorporação imobiliária, aquisição de imóveis, aluguéis, loteamento), o que permite filtrar CRIs parecidos com a carteira de uma incorporadora.
- `classe` traz a taxa em texto livre (`IGP-M + 8,5%`); será preciso extrair indexador e spread na silver.

**Etapa 2 — bronze:** 3 arquivos (`geral`, `creditos`, `classe`), anos 2024 a 2026, colunas selecionadas (D18–D21).

- Tabelas: [`sql/01_bronze/02_cvm_cri.sql`](../sql/01_bronze/02_cvm_cri.sql)
- Ingestão: [`src/ingestao/cvm_cri.py`](../src/ingestao/cvm_cri.py)
- Conferência: [`sql/99_checks/04_bronze_cvm.sql`](../sql/99_checks/04_bronze_cvm.sql)

**Tabelas criadas:** `Success. No rows returned`.

**Primeira carga** (`python -m src.ingestao.cvm_cri`):

```
[OK]   2024 | bronze.cvm_cri_geral       |  24,232 linhas
[OK]   2024 | bronze.cvm_cri_creditos    |  24,232 linhas
[OK]   2024 | bronze.cvm_cri_classe      |  44,323 linhas
[OK]   2025 | bronze.cvm_cri_geral       |  26,691 linhas
[OK]   2025 | bronze.cvm_cri_creditos    |  26,691 linhas
[OK]   2025 | bronze.cvm_cri_classe      |  51,928 linhas
[OK]   2026 | bronze.cvm_cri_geral       |  22,578 linhas
[OK]   2026 | bronze.cvm_cri_creditos    |  22,578 linhas
[ERRO] 2026 | bronze.cvm_cri_classe      | Error tokenizing data. C error: EOF inside string starting at row 29665
```

- Números de 2025 idênticos à exploração; `geral` e `creditos` com o mesmo total em todos os anos (um registro de cada por informe).
- **Erro em 2026/classe:** um campo de texto livre contém aspas (`"`) sem fechamento, e o leitor de CSV passou a tratar o resto do arquivo como um único texto.
- **Correção:** se a leitura padrão falhar, o script relê o arquivo tratando aspas como caractere comum (`quoting=QUOTE_NONE`), mantendo a validação de quantidade de colunas (D22). O erro ficou registrado em `bronze.etl_log`.

**Recarga de 2026** (`python -m src.ingestao.cvm_cri 2026`):

```
[OK]   2026 | bronze.cvm_cri_geral       |  22,578 linhas
[OK]   2026 | bronze.cvm_cri_creditos    |  22,578 linhas
       inf_mensal_cri_classe_2026.csv: aspas sem fechamento; relendo com quoting=QUOTE_NONE
[OK]   2026 | bronze.cvm_cri_classe      |  45,279 linhas
```

Fallback acionado e validado: todas as linhas com a quantidade correta de colunas.

**Total na bronze da CVM:** 73.501 (geral) · 73.501 (creditos) · 141.530 (classe) = **288.532 linhas**.

**Conferência no Supabase** ([`sql/99_checks/04_bronze_cvm.sql`](../sql/99_checks/04_bronze_cvm.sql)):

| arquivo | ano | linhas | certificados | primeira_ref | ultima_ref |
|---|---|---|---|---|---|
| classe | 2024 | 44.323 | 2.431 | 2024-01 | 2024-12 |
| classe | 2025 | 51.928 | 2.575 | 2025-01 | 2025-12 |
| classe | 2026 | 45.279 | 2.688 | 2026-01 | 2026-10 |
| creditos | 2024 | 24.232 | 2.431 | 2024-01 | 2024-12 |
| creditos | 2025 | 26.691 | 2.575 | 2025-01 | 2025-12 |
| creditos | 2026 | 22.578 | 2.688 | 2026-01 | 2026-10 |
| geral | 2024 | 24.232 | 2.431 | 2024-01 | 2024-12 |
| geral | 2025 | 26.691 | 2.575 | 2025-01 | 2025-12 |
| geral | 2026 | 22.578 | 2.688 | 2026-01 | 2026-10 |

- Mesma quantidade de certificados nos 3 arquivos em cada ano → arquivos consistentes entre si.
- Mercado em crescimento: 2.431 → 2.575 → 2.688 certificados informados.
- 2026 disponível até a referência de outubro.

**Reenvios:** 0 certificados com mais de uma versão no mesmo mês, em todos os anos. O arquivo publicado já traz só a última versão de cada informe; a silver mantém a regra de "versão mais recente" como proteção.

**Espaço ocupado:**

| tabela | tamanho |
|---|---|
| cvm_cri_classe | 38 MB |
| cvm_cri_creditos | 35 MB |
| cvm_cri_geral | 32 MB |
| bcb_series_raw | 136 kB |
| etl_log | 32 kB |

Total da bronze ≈ 105 MB (≈ 21% do limite de 500 MB do plano gratuito).

✅ Passo concluído: bronze da CVM carregada e conferida.

## 01/12/2026 — Passo 7: silver da CVM

**Etapa 1 — perfil dos dados:** antes de modelar a silver, verificar a chave da tabela `classe`, os padrões do texto de taxa e o tipo de lastro dos CRIs.

- Consultas: [`sql/99_checks/05_perfil_cvm.sql`](../sql/99_checks/05_perfil_cvm.sql)

**Padrões da taxa (2026, 30 mais frequentes):** texto livre, sem padrão único. Exemplos:

| taxa_juros | ocorrências |
|---|---|
| 8.00% a.a. + IPCA | 585 |
| 10.00% a.a. + IPCA | 279 |
| 100% CDI + 5% a.a. | 245 |
| Atualização Monetária: Mensal, de acordo com a var... | 211 |
| CDI + 4,0000% a.a. | 199 |
| IPCA + 12,6825% | 140 |
| IPCA + 13.000 % a.a. | 129 |
| 0.000 % a.a. (Pré) | 128 |
| 100% do DI + 6,00% a.a. | 115 |
| 11,00% a.a. | 115 |
| 8,00% a.a. + IGP-M | 110 |
| 3.50% a.a. + CDI | 108 |

Variações encontradas: indexador antes ou depois do spread; vírgula ou ponto decimal; `CDI` ou `DI`; percentual do CDI (`100% CDI`) junto com spread; taxas prefixadas sem indexador; texto descritivo longo. Regras de extração definidas para a silver:
1. **Indexador:** IPCA, CDI (inclui "DI"), IGP-M, INCC, TR; sem indexador e com taxa → PRE; demais → OUTRO.
2. **Percentual do CDI:** número antes de `% CDI`/`% do DI`; se CDI sem percentual, 100%.
3. **Spread:** primeiro número seguido de `%` depois de remover o percentual do CDI; vírgula convertida em ponto.

**Classe × situação (2026):**

| classe | situação | ocorrências |
|---|---|---|
| Sênior | Adimplente | 33.760 |
| Subordinada | Adimplente | 6.491 |
| Sênior | Em atraso | 2.357 |
| Mezanino | Adimplente | 1.836 |
| Subordinada | Em atraso | 781 |
| Mezanino | Em atraso | 54 |

≈ 7% das séries-mês em atraso em 2026 (3.192 de 45.279); proporcionalmente mais atraso na subordinada (10,7%) que na sênior (6,5%), como esperado pela estrutura de subordinação.

**Natureza do lastro (out/2026, R$ bi):**

| incorporação | aquisição de imóveis | aluguéis | loteamento | multipropriedade | home equity | outros |
|---|---|---|---|---|---|---|
| 9,55 | 36,48 | 7,69 | 0,10 | 0,00 | 3,45 | 4,94 |

Aquisição de imóveis concentra ~59% do lastro informado; incorporação imobiliária, segmento mais próximo de uma incorporadora, ~15%.

**Chave da tabela `classe`:**

| linhas | chaves_distintas (cert + mês + classe + série) | chaves_com_cetip |
|---|---|---|
| 141.530 | 140.430 | 140.674 |

Nem certificado + mês + classe + série, nem acrescentando o código CETIP, identificam cada linha: sobram 856 linhas repetidas. Investigação: separar duplicatas exatas (linha inteira igual) de linhas com a mesma chave e valores diferentes.

**Investigação das duplicidades:**

| linhas | linhas_distintas | duplicatas_exatas |
|---|---|---|
| 141.530 | 141.401 | 129 |

129 cópias exatas; as demais (~727) têm a mesma chave com valores diferentes. Exemplos:

| certificado | mês | série | ISIN | taxa | qtd | valor_certificados |
|---|---|---|---|---|---|---|
| 15C0143533 | 2024-01 | 31 | 15C0143533 | Taxa DI + 10,879% | 61 | 3.419.955,41 |
| 15C0143533 | 2024-01 | 31 | 15C0143533 | Taxa DI + 10,879% | 61 | 0,00 |
| 15C0143533 | 2024-01 | 31 | 00000 | Taxa DI + 10,808% | 61 | 3.419.955,41 |
| 15C0143533 | 2024-01 | 31 | 00000 | Taxa DI + 10,808% | 61 | 0,00 |
| BRAPCSCRIJL8 | 2025-04 | 1 | BRAPCSCRIJL8 | IPCA + 13% | 29.100 | 26.691.882,49 |
| BRAPCSCRIJL8 | 2025-04 | 1 | BRAPCSCRIJL8 | IPCA + 13% | 11.000 | 0,00 |

**Leitura:** são erros de preenchimento da securitizadora no informe (linhas extras com saldo zerado, ISIN `00000`, taxa digitada de forma divergente), não séries diferentes.

**Regra adotada (D24):** para cada série e mês, manter 1 linha, preferindo nesta ordem: saldo > 0 → ISIN válido (diferente de `00000`) → maior saldo → linha mais recente. A coluna `qtd_linhas_origem` registra quantas linhas existiam, para auditoria.

**Etapa 2 — silver:** [`sql/02_silver/03_cri.sql`](../sql/02_silver/03_cri.sql)

- `silver.to_num` / `silver.to_dt`: conversões seguras (texto inválido vira nulo, sem derrubar a carga).
- `silver.cri_informe`: 1 linha por certificado e mês (geral + créditos, versão mais recente).
- `silver.cri_serie`: 1 linha por série e mês, com a taxa decomposta em `indexador`, `percentual_cdi` e `spread_aa`.
- `silver.atualizar_cri()`: recarga completa a partir da bronze.

Testado antes em Postgres local com casos reais de taxa:

| texto | indexador | % CDI | spread |
|---|---|---|---|
| 8.00% a.a. + IPCA | IPCA | | 8.00 |
| 100% CDI + 5% a.a. | CDI | 100 | 5 |
| 3.50% a.a. + CDI | CDI | 100 | 3.50 |
| 100% do DI + 6,00% a.a. | CDI | 100 | 6.00 |
| 120% do CDI | CDI | 120 | 0 |
| Taxa DI + 10,879% a. | CDI | 100 | 10.879 |
| IPCA + 13.000 % a.a. | IPCA | | 13.000 |
| 11,00% a.a. | PRE | | 11.00 |
| 8,00% a.a. + IGP-M | IGP-M | | 8.00 |
| Atualização Monetária: ... | OUTRO | | |

Testes de qualidade: [`sql/99_checks/06_silver_cri.sql`](../sql/99_checks/06_silver_cri.sql)

**Execução no Supabase:** aviso de "operação destrutiva" por causa do `truncate` dentro da função; confirmado (afeta só as tabelas silver da CVM, reconstruídas na mesma chamada).

`select silver.atualizar_cri();` → `{"cri_serie": 140674, "cri_informe": 73501}`

- `cri_informe` = 73.501 = total de informes da bronze (sem reenvios).
- `cri_serie` = 140.674 = chaves distintas (certificado + mês + classe + série + CETIP) apuradas no perfil → 856 linhas repetidas consolidadas.

**Testes de qualidade — 1ª rodada** ([`sql/99_checks/06_silver_cri.sql`](../sql/99_checks/06_silver_cri.sql)):

| informes | séries | séries com duplicidade | linhas descartadas |
|---|---|---|---|
| 73.501 | 140.674 | 548 | 856 |

Conversões que falharam: **0** em `valor_certificados`, `data_vencimento` e `nao_pagos`.

Decomposição da taxa (out/2026):

| indexador | séries | % com spread | spread médio | saldo (R$ bi) |
|---|---|---|---|---|
| IPCA | 1.383 | 99,0 | 9,94 | 37,08 |
| CDI | 829 | 98,6 | 3,60 | 28,63 |
| IGP-M | 121 | 99,2 | 12,01 | 20,26 |
| TR | 49 | 98,0 | 8,83 | 6,06 |
| PRE | 174 | 100,0 | 10,32 | 5,75 |
| OUTRO | 91 | 0,0 | — | 1,30 |
| INCC | 43 | 100,0 | 11,49 | 1,24 |

Casos não resolvidos (amostra) e ajuste aplicado:

| padrão | problema | ajuste |
|---|---|---|
| `100 % IPCA + 9,00 %` | spread lido como 100 | remover "percentual do indexador" de qualquer indexador, não só do CDI |
| `IPCA (Acumulado) + 1`, `Não definido + 4.000` | número sem `%` | 2ª regra: número depois de `+` |
| `0.0892`, `0.148`, `11,15`, `0` | só o número, sem indexador | indexador `NAO_INFORMADO`; número < 1 tratado como fração (0.0892 → 8,92%) |
| `DI`, `CDI`, `IPCA` | indexador sem spread | spread 0 |
| `Atualização Monetária: Mensal, de acordo com a var` | texto cortado em 50 caracteres na própria fonte | permanece `OUTRO` (informação irrecuperável) |

Regras revisadas testadas em Postgres local com os padrões acima (D28).

**Ocorrência:** ao reaplicar e recarregar pelo SQL Editor, o painel retornou `Unable to reach the server`. Verificação posterior: `silver.cri_serie` sem nenhum `NAO_INFORMADO` e `atualizado_em` da carga anterior → a nova versão não chegou a ser gravada/executada (transação desfeita, dados intactos).

**Solução (D29):** executar scripts e recargas pelo Python, sem depender do limite de tempo do painel:
- [`src/transformacao/aplicar_sql.py`](../src/transformacao/aplicar_sql.py): aplica um arquivo `.sql` (DDL, funções, migrações).
- [`src/transformacao/atualizar_silver.py`](../src/transformacao/atualizar_silver.py): chama `atualizar_indicadores()` e `atualizar_cri()`, mede o tempo e grava no `etl_log`.

Ambos testados em Postgres local com os drivers psycopg 3 e psycopg2.

**Execução pelo Python:**

```
[OK]   sql/02_silver/03_cri.sql aplicado
[OK]   silver.atualizar_indicadores()     | 7055 | 4.2s
[OK]   silver.atualizar_cri()             | {'cri_serie': 140674, 'cri_informe': 73501} | 50.5s
```

A recarga da CVM leva ~50 s, acima do tempo de resposta do painel — confirma a causa do erro e a decisão D29.

**Testes de qualidade — 2ª rodada (regras D28):**

| indexador | séries | % com spread | spread médio | saldo (R$ bi) |
|---|---|---|---|---|
| IPCA | 1.383 | 99,9 | 9,73 | 37,08 |
| CDI | 829 | 100,0 | 3,58 | 28,63 |
| IGP-M | 121 | 99,2 | 11,91 | 20,26 |
| TR | 49 | 100,0 | 8,65 | 6,06 |
| PRE | 174 | 100,0 | 10,32 | 5,75 |
| INCC | 43 | 100,0 | 11,49 | 1,24 |
| NAO_INFORMADO | 53 | 100,0 | 8,32 | 1,15 |
| OUTRO | 38 | 0,0 | — | 0,15 |

`OUTRO` caiu de R$ 1,30 bi para R$ 0,15 bi (0,1% do saldo).

Restante (bloco 4): erros de digitação na fonte — `43,41% a.a. + IGP-M`, `IPCA + 77,64%`, `103,6709% a.a + IPCA` (provável taxa acumulada ou percentual do indexador digitado como spread), `DI + 150%` / `106 % a.a. + CDI` (percentual do CDI escrito como spread), `PREFIXADO` sem taxa, `58,8483a.a` sem `%`, textos cortados e nulos.

**Decisão (D30):** parar de refinar expressões para casos individuais (retorno decrescente) e criar a coluna `taxa_valida` — indexador reconhecido e spread entre 0 e 30% a.a. Análises de taxa usam só `taxa_valida = true`; o saldo dos demais continua nas análises de volume e inadimplência. Últimos ajustes simples incluídos:
- `PREFIXADO` → PRE;
- número seguido de `a.a` sem `%` (`7,9 a.a + IPCA`) → spread;
- CDI com número ≥ 100 e sem percentual explícito (`DI + 150%`, `106 % a.a. + CDI`) → percentual do CDI, spread 0.

Migração: [`sql/02_silver/04_cri_taxa_valida.sql`](../sql/02_silver/04_cri_taxa_valida.sql) · Testado em Postgres local.

**Aplicação:** `aplicar_sql` (migração + função) e `atualizar_silver cri` → `{'cri_serie': 140674, 'cri_informe': 73501}` em 73,5 s.

**Ocorrência:** a primeira consulta de cobertura foi executada antes do fim da recarga e retornou 0 séries válidas (coluna recém-criada, ainda nula). Repetida após o `[OK]`.

**Cobertura da taxa válida (out/2026):**

| séries | séries com taxa válida | % séries | % saldo |
|---|---|---|---|
| 2.690 | 2.610 | 97,0 | 79,0 |

97% das séries, mas só 79% do saldo: as ~80 séries inválidas concentram ~21% do saldo. Investigar se são séries grandes com taxa mal digitada ou saldo fora da realidade.

**Séries inválidas por saldo (out/2026, 15 maiores):**

| certificado | classe | taxa (texto) | spread lido | saldo (R$ mi) | % do saldo total |
|---|---|---|---|---|---|
| BRBSCSCRI7Y4 | Subordinada | IGP-M + 77.504 % a.a | 77,50 | 4.463,2 | 4,45 |
| BRBSCSCRI6T6 | Subordinada | 44,81% a.a. + IGP-M | 44,81 | 2.241,7 | 2,23 |
| BRBSCSCRI5G5 | Subordinada | 42,14% a.a. + IGP-M | 42,14 | 1.956,0 | 1,95 |
| BRBSCSCRI5L5 | Subordinada | 45,59% a.a. + IGP-M | 45,59 | 1.548,4 | 1,54 |
| BRBSCSCRI715 | Subordinada | 51,11% a.a. + IGP-M | 51,11 | 1.277,4 | 1,27 |
| … (mais 9 séries subordinadas da mesma emissora, 32% a 54% + IGP-M ou pré) | | | | | |
| BRIMWLCRIJ76 | Sênior | 97,5% + DI | 97,5 | 527,3 | 0,53 |

**Correção de premissa:** na 2ª rodada classifiquei spreads acima de 40% como erro de digitação. A lista mostra outra coisa: quase todo o saldo "inválido" está em **séries subordinadas de uma mesma securitizadora** (prefixo `BRBSCS`), com IGP-M + 32% a 77% ou pré de 52%. Taxas assim são compatíveis com classes subordinadas/residuais, normalmente retidas pelo originador e remuneradas pelo excesso de spread da carteira — não são erro de preenchimento. O corte de 30% estava excluindo dado legítimo.

Outro caso: `97,5% + DI` é **97,5% do CDI**, não spread de 97,5 — o padrão `N% + DI` não era reconhecido.

**Ajustes (D31):**
- percentual do CDI aceita `+` entre o `%` e o DI (`97,5% + DI` → 97,5% do CDI; `100% + DI + 5,0%` → 100% + 5,0);
- `taxa_valida` passa a significar "taxa lida corretamente": indexador reconhecido e spread entre 0 e **100**% a.a. Valores acima de 100 (ex.: `103,67% a.a + IPCA`) continuam inválidos;
- análises de **taxa de mercado** usam a classe **Sênior**; subordinadas aparecem separadas.

Testado em Postgres local com os casos acima.

**Aplicação:** `aplicar_sql 03_cri.sql` + `atualizar_silver cri` → 140.674 séries / 73.501 informes em 73,6 s.

**Cobertura e spread por classe (out/2026):**

| classe | séries | % séries válidas | % saldo válido | mediana spread IPCA+ | mediana spread CDI+ | saldo (R$ bi) |
|---|---|---|---|---|---|---|
| Sênior | 2.094 | 98,6 | 99,2 | 9,50 | 3,50 | 71,63 |
| Subordinada | 476 | 97,9 | 99,8 | 10,50 | 4,50 | 27,90 |
| Mezanino | 120 | 97,5 | 100,0 | 12,00 | 4,90 | 0,81 |

- Cobertura acima de 99% do saldo em todas as classes (antes: 79%).
- Escada de risco coerente: o spread mediano sobe de Sênior → Subordinada → Mezanino, tanto em IPCA quanto em CDI.
- Referência de mercado para comparar captações: **CRI sênior ≈ IPCA + 9,5% a.a. ou CDI + 3,5% a.a.** (mediana, out/2026).

✅ Passo concluído: silver da CVM validada.

## 07/12/2026 — Passo 8: carteira sintética (bronze)

**Escopo aprovado:** pró-soluto de incorporadora do segmento econômico, 5.000 contratos.

**Modelo de geração** ([`src/geracao/carteira_sintetica.py`](../src/geracao/carteira_sintetica.py), semente 42):

| Elemento | Regra |
|---|---|
| Empreendimentos | 20 fictícios em 12 cidades; lançamento entre jun/2020 e dez/2025; chaves 24 a 30 meses depois |
| Vendas | jan/2021 a set/2026, até 36 meses após o lançamento |
| Contrato | imóvel de R$ 190 a 320 mil; pró-soluto de 6% a 12% do imóvel; 36, 48 ou 60 parcelas mensais |
| Correção | **INCC** até as chaves e **IPCA** depois, com os índices reais de `silver.indicadores` |
| Perfis de risco | bom 66%, médio 24%, ruim 10% — definem chance de atrasar, de regularizar e de quitar |
| Cadeia de atraso | em dia → atrasa (prob. do perfil × fator Selic); em atraso → regulariza tudo ou acumula mais uma parcela |
| Fator macro | Selic meta do mês: 10% a.a. = 1,0; cada ponto acima aumenta 4% a chance de atraso |
| Distrato | a partir de 6 parcelas em atraso, 6% ao mês; parcelas não pagas viram `cancelada` |
| Quitação antecipada | só clientes em dia; probabilidade maior no mês das chaves |
| Encargos | pagamento em atraso com multa de 2% + juros de 1% a.m. pro rata |

**Calibração (testada em Postgres local):** a 1ª versão gerou só 0,9% de carteira vencida, abaixo do esperado para pró-soluto. Ajustes: menor chance de regularização, distrato mais lento, perfil ruim um pouco maior. Resultado final:

| Indicador | Valor |
|---|---|
| Contratos / parcelas | 5.000 / ~240 mil |
| Contratos ativos / quitados / distratados | 75,1% / 17,6% / 7,3% |
| Carteira em aberto | R$ 53,4 mi |
| Vencido | R$ 2,4 mi (4,4% da carteira em aberto) |
| Aging do vencido (R$ mi) | 1–30: 0,34 · 31–60: 0,28 · 61–90: 0,22 · 91–180: 0,48 · 181–360: 0,50 · >360: 0,52 |

- Tabelas: [`sql/01_bronze/03_carteira_sintetica.sql`](../sql/01_bronze/03_carteira_sintetica.sql)
- Gravação local de teste: ~40 s; segunda execução substitui a primeira sem duplicar.

**Ocorrências ao executar no computador local:**

1. `failed to resolve host 'db.<ref>.supabase.co'` — o `.env` apontava para a conexão direta (IPv6).
2. `ImportError: DLL load failed ... Uma política de Controle de Aplicativo bloqueou este arquivo` ao importar o pandas — bloqueio do Windows, não do projeto.
3. **O projeto do Supabase foi excluído por engano.** Todo o banco precisa ser reconstruído.

## 07/12/2026 — Reconstrução do banco

Como todo o banco está versionado em scripts idempotentes (D5, D13, D20, D25, D33), a reconstrução não depende de nenhum passo manual registrado só na memória. Para torná-la um comando único:

- [`src/pipeline.py`](../src/pipeline.py): executa em ordem `sql` (todos os scripts de `00_setup`, `01_bronze`, `02_silver`) → `bcb` → `cvm` → `silver` → `carteira`. Aceita etapas avulsas (`python -m src.pipeline sql bcb`).
- [`src/test_conexao.py`](../src/test_conexao.py) reescrito sem pandas: mostra a versão do servidor e as camadas existentes.

Teste em banco Postgres vazio: etapa `sql` criou as 3 camadas e as 11 tabelas, todas com RLS, em 0,3 s; segunda execução sem erro (idempotente).

**R1 — novo projeto:** criado no Supabase (região São Paulo), `.env` com Session pooler. `python src/test_conexao.py` → `PostgreSQL 17.12 · Camadas: (nenhuma ainda) · Conexão OK`.

**R2 — estrutura e Banco Central:** `python -m src.pipeline sql bcb`

```
=== sql ===            8 scripts aplicados em 23,1 s
=== bcb ===
[OK]    433 | IPCA - variação % mensal        |    94 registros
[OK]     12 | CDI - % ao dia                  |  1991 registros
[OK]     11 | Selic efetiva (over) - % ao dia |  1991 registros
[OK]    432 | Selic meta (Copom) - % ao ano   |  2898 registros
[OK]    192 | INCC-M - variação % mensal      |    95 registros   (INCC de nov/2026 já publicado)
```

**R3 — pandas bloqueado:** `numpy` importava normalmente; `python -m pip install --force-reinstall --no-cache-dir pandas` resolveu (pandas 3.1.2). Nenhuma configuração de segurança do Windows foi alterada.

**R4 — CVM, silver e carteira:** `python -m src.pipeline cvm silver carteira`

```
[OK]   2024 | geral 24.232 · creditos 24.232 · classe 44.323
[OK]   2025 | geral 26.691 · creditos 26.691 · classe 51.928
[OK]   2026 | geral 23.676 · creditos 23.676 · classe 47.574   (fallback de aspas acionado)
--- cvm concluída em 177,7 s
[OK]   silver.atualizar_indicadores() | 7069 | 3,1 s
```

**Ocorrência:** `atualizar_cri()` ficou sem resposta no terminal. No banco: nenhuma consulta ativa em `pg_stat_activity` e `silver.cri_serie` vazia → a conexão caiu durante a consulta longa (sem tráfego por vários minutos) e a transação foi desfeita; o Python ficou esperando indefinidamente.

**Correções (D37):**
- `src/db.py`: *keepalives* TCP na conexão (pacote a cada 30 s), para roteador/firewall não derrubarem conexões ociosas.
- `atualizar_cri()` dividida em `atualizar_cri_informe()` e `atualizar_cri_serie()`, chamadas pelo Python em transações separadas (consultas mais curtas). A função original continua existindo e chama as duas.

Testado em Postgres local com psycopg 3 e psycopg2.

**R5 — silver e carteira:** `aplicar_sql 03_cri.sql` + `python -m src.pipeline silver carteira`

```
[OK]   silver.atualizar_indicadores()   |   7.069 | 2,8 s
[OK]   silver.atualizar_cri_informe()   |  74.599 | 31,1 s
[OK]   silver.atualizar_cri_serie()     | 142.921 | 36,0 s
Carteira: 5.000 contratos | 239.904 parcelas | em aberto R$ 51,7 mi | vencida R$ 2,3 mi (4,5%)
[OK]   gravado em bronze.carteira_contratos_raw e bronze.carteira_parcelas_raw   (85,7 s)
```

Com a divisão em duas transações, cada etapa da silver da CVM terminou em ~30 s e sem perda de conexão.

✅ **Reconstrução concluída.** Banco recriado do zero a partir do repositório, com dados atualizados (CVM até a última referência publicada, INCC de nov/2026).

## 07/12/2026 — Passo 9: silver da carteira

- Script: [`sql/02_silver/05_carteira.sql`](../sql/02_silver/05_carteira.sql) — `silver.carteira_contratos` (safra, % pró-soluto, comprometimento de renda, fase da obra) e `silver.carteira_parcelas` (dias de atraso, faixa de aging, encargos, saldo em aberto). `perfil_risco` não é levado para a silver: é parâmetro da simulação, não informação que a área teria.
- Testes: [`sql/99_checks/07_silver_carteira.sql`](../sql/99_checks/07_silver_carteira.sql) — reconciliação bronze × silver e regras de consistência.
- Pipeline: a etapa `carteira` agora gera a bronze e já atualiza a silver.

**Bugs do gerador encontrados pelos testes de consistência (teste local):**

| teste | resultado | causa | correção |
|---|---|---|---|
| `vencida_sem_atraso` | 15 | parcelas que vencem **na** data-base marcadas como vencidas com 0 dia de atraso | parcela que vence na data-base fica `a_vencer` |
| `pagamento_futuro` | 129 | regularizações e pagamentos com poucos dias de atraso caindo **depois** da data-base | se o pagamento cairia após a data-base, a parcela fica em atraso na posição |

Após a correção, todos os testes zerados e reconciliação bronze × silver exata (contratos, parcelas e valor). O resumo da carteira muda um pouco: a carteira precisa ser gerada de novo.

**Execução no Supabase:** `aplicar_sql 05_carteira.sql` + `python -m src.pipeline carteira`

| Indicador | Valor |
|---|---|
| Contratos / parcelas | 5.000 / 239.820 |
| Ativos / quitados / distratados | 74,6% / 18,0% / 7,3% |
| Carteira em aberto | R$ 52,5 mi |
| Vencida | R$ 2,2 mi (4,2%) |
| Aging do vencido (R$ mi) | 1–30: 0,36 · 31–60: 0,29 · 61–90: 0,22 · 91–180: 0,46 · 181–360: 0,42 · >360: 0,44 |

`silver.atualizar_carteira()` → 5.000 contratos e 239.820 parcelas em 11,2 s (etapa completa: 97,6 s).

**Testes de consistência no Supabase:** todos 0.

| vencida_sem_atraso | vencida_sem_faixa | a_vencer_ja_vencida | paga_sem_data | pagamento_futuro | encargo_sem_atraso |
|---|---|---|---|---|---|
| 0 | 0 | 0 | 0 | 0 | 0 |

✅ Passo concluído: silver da carteira validada. **Camada silver completa** (indicadores, CRIs e carteira).

## 07/12/2026 — Passo 10: camada gold

**Escopo aprovado:** 5 visões ligadas às responsabilidades da vaga, mais KPIs e lastro.

| Objeto | Tipo | Pergunta |
|---|---|---|
| `gold.vw_aging_carteira` | view | Aging + PDD por empreendimento, cidade, UF e fase da obra |
| `gold.vw_kpis_carteira` | view | Resumo da data-base: saldo, vencido, over 90, PDD, distratos |
| `gold.vw_inadimplencia_safra` | materialized view | Curva de safra: % over 90 (estoque) e % ever 90 (acumulado) por meses de vida |
| `gold.vw_curva_recebimento` | materialized view | Previsto × recebido por mês e projeção dos meses futuros |
| `gold.vw_painel_cri` | materialized view | Mercado de CRI por mês, classe e indexador: saldo, atraso, spread (p25/mediana/p75/ponderado) |
| `gold.vw_cri_lastro` | view | Natureza do lastro e inadimplência da carteira dos CRIs |
| `gold.vw_referencia_captacao` | view | Custo de captação via CRI sênior (IPCA+ e CDI+) com CDI atual e IPCA 12 meses |
| `gold.premissa_pdd` | tabela | Percentual de provisão por faixa de atraso |
| `gold.atualizar()` | função | Atualiza as materialized views |

Scripts: [`sql/03_gold/`](../sql/03_gold/) · Conferência: [`sql/99_checks/08_gold.sql`](../sql/99_checks/08_gold.sql) · Pipeline: nova etapa `gold`.

**Ajuste durante o teste local:** a 1ª versão da curva de safra media só o **estoque** acima de 90 dias, que sobe e desce conforme clientes regularizam ou distratam — a curva não era monótona (ex.: 1,22% aos 24 meses e 1,06% aos 36). Incluída a métrica **ever 90** (acumulado de parcelas que já passaram de 90 dias), padrão de mercado para comparar safras (D42). Com índices simulados, as safras mais novas aparecem levemente piores (efeito da Selic mais alta, D34):

| safra | 6 meses | 12 meses | 24 meses | 36 meses |
|---|---|---|---|---|
| 2021 | 0,49% | 1,76% | 4,69% | 7,19% |
| 2023 | 0,55% | 2,12% | 5,06% | 7,54% |
| 2025 | 0,56% | 2,37% | | |

Reaplicação do script e nova atualização sem erro (idempotente).

**Aplicação no Supabase:** `python -m src.pipeline sql gold`.

**KPIs da carteira (data-base 31/10/2026):**

| Indicador | Valor |
|---|---|
| Contratos (ativos / quitados / distratados) | 5.000 (3.732 / 901 / 367) |
| Taxa de distrato | 7,34% |
| Pró-soluto originado | R$ 115,0 mi |
| Saldo em aberto | R$ 52,5 mi |
| Vencido | R$ 2,19 mi (4,16%) |
| Over 90 | R$ 1,32 mi (2,50%) |
| PDD | R$ 1,15 mi (2,20% do saldo) |

**Curva de safra — ever 90 (% do pró-soluto originado), com índices reais:**

| safra | 6 meses | 12 meses | 24 meses | 36 meses |
|---|---|---|---|---|
| 2021 | 0,49 | 1,73 | 5,28 | 8,14 |
| 2022 | 0,59 | 2,30 | 5,22 | 7,53 |
| 2023 | 0,54 | 2,14 | 4,92 | 7,39 |
| 2024 | 0,46 | 2,04 | 4,69 | — |
| 2025 | 0,60 | 2,35 | — | — |
| 2026 | 0,71 | — | — | — |

**Leitura:** a safra 2021 tem a pior curva no longo prazo — foi vendida com Selic de 2% e atravessou o ciclo de alta (13,75% em 2023, ~15% em 2025-26) em plena fase de pagamento. A safra 2026, vendida com Selic alta, tem o pior início (0,71% aos 6 meses). Os efeitos vêm do fator macro da simulação (D34): o resultado mostra que o modelo responde ao cenário de juros como esperado.

✅ Passo concluído: camada gold no Supabase.

## 07/12/2026 — Passo 11: comparação de captações (Excel)

**Premissas aprovadas:** R$ 100 mi, 60 meses, carência de 12 meses (juros pagos), amortização SAC depois; custo do CRI de 1,5% inicial + 0,3% a.a.

- Gerador: [`src/excel/comparacao_captacoes.py`](../src/excel/comparacao_captacoes.py) → [`excel/comparacao_captacoes.xlsx`](../excel/comparacao_captacoes.xlsx)
- Taxas lidas de `gold.vw_referencia_captacao` (spread mediano de CRI sênior, CDI atual, IPCA 12 meses); sem banco, usa valores de referência.
- Abas: Leia-me · Premissas · Fluxo CRI IPCA · Fluxo CRI CDI · Fluxo Divida · Comparativo (TIR, custo real, equivalente CDI+, VPL a CDI, ranking, gráfico do saldo) · Cenários (sensibilidade e estrutura mais barata por IPCA × CDI).
- 1.539 fórmulas, 0 erros após recálculo; saldo final = 0 nas três estruturas (checagem do SAC).

**Resultado com taxas de referência** (IPCA 12m 4,50% estimado · CDI 13,65% · CRI IPCA+ 9,50% · CRI CDI+ 3,50% · dívida CDI+ 2,80%):

| Estrutura | Custo efetivo a.a. | Custo real a.a. | Equivalente CDI+ | VPL a CDI (R$ mi) | Ranking |
|---|---|---|---|---|---|
| CRI IPCA+ | 15,44% | 10,46% | 1,57% | −4,1 | 1 |
| Dívida bancária CDI+ | 18,03% | 12,94% | 3,85% | −9,2 | 2 |
| CRI CDI+ | 18,74% | 13,63% | 4,48% | −10,8 | 3 |

**Leitura:** com o CDI em 13,65% e o IPCA em ~4,5%, o juro real embutido no CDI é ~8,8% a.a.; somado ao spread da dívida (2,8%), o custo real da dívida passa de 11,8% a.a., acima dos 9,5% de spread real do CRI IPCA+ — por isso o CRI IPCA+ fica ~260 bps mais barato, **mas** o emissor assume o risco de inflação. A aba Cenários mostra a virada: com IPCA de 6% a 7% e CDI em 10% a 11,5%, a dívida bancária passa a ser a mais barata.

**Pendente:** gerar a planilha com as taxas reais da gold.

## 07/12/2026 — Passo 12: Power Pivot e tabelas dinâmicas (Excel)

**Pedido:** mostrar Power Pivot (modelo de dados + DAX com CALCULATE e filtros) e tabelas dinâmicas como base de gráficos.

**Limitação técnica:** o modelo de dados do Power Pivot e as tabelas dinâmicas não podem ser gerados por script de forma confiável (o modelo é um banco interno do Excel). Solução (D47): o script exporta a base em modelo estrela e o modelo é montado no Excel, seguindo o roteiro documentado — o que também demonstra o domínio da ferramenta.

- Exportação: [`src/excel/exportar_base_powerpivot.py`](../src/excel/exportar_base_powerpivot.py) → `excel/dados/` (fParcelas, dContratos, dCalendario, dFaixa; fora do git)
- Roteiro, relacionamentos e 14 medidas DAX: [`excel/power_pivot.md`](../excel/power_pivot.md)
- Conceitos DAX cobertos: `CALCULATE` com filtros, `DIVIDE`, `SUMX` + `RELATED`, `ALL`, `USERELATIONSHIP` (relação inativa por data de pagamento), `DISTINCTCOUNT`.

Testado em Postgres local: 239.880 parcelas, 5.000 contratos, 4.017 datas, 7 faixas.

**Exportação no computador local:** `python -m src.excel.exportar_base_powerpivot` → fParcelas 239.820 · dContratos 5.000 · dFaixa 7 · dCalendario 4.017.

**Status:** montagem do modelo no Excel adiada a pedido (ver Pendências no README).

## 08/12/2026 — Passo 13: Power BI

**Ocorrência:** o roteiro de conexão listou as 7 visões gold para marcar no Navegador do Power BI sem verificar como o conector exibe cada tipo de objeto. O conector PostgreSQL do Power BI **não lista materialized views** — `vw_inadimplencia_safra`, `vw_curva_recebimento` e `vw_painel_cri` não apareceriam.

**Correção (D49):** as materialized views passam a se chamar `gold.mv_*` e cada uma ganha uma view comum `gold.vw_*` (`select * from gold.mv_*`) com o nome original. Power BI e consultas continuam usando `vw_*`; o pipeline atualiza as `mv_*`. Script testado em três situações: atualização a partir da versão anterior, reexecução e banco vazio.

**Conexão Power BI → Supabase (PostgreSQL, modo Importar, Session pooler):**

- Erro: `O certificado remoto é inválido, de acordo com o procedimento de validação` — o certificado do Supabase é emitido por uma autoridade própria, que o Windows não reconhece.
- Solução: baixar o certificado em **Database → Settings → SSL Configuration → Download certificate** e instalar em **Usuário Atual → Autoridades de Certificação Raiz Confiáveis**; reabrir o Power BI. (Na 1ª tentativa o repositório foi escolhido automaticamente e o erro continuou.)
- Resultado: Navegador aberto com as visões da gold.

**Carga das 7 visões:** falhou com `(EMAXCONNSESSION) max clients reached in session mode - max clients are limited to pool_size: 15` — o Power BI abre várias conexões em paralelo e excede o limite do Session pooler no plano gratuito.

- Solução: **Opções → Arquivo atual → Carregamento de Dados → Carregamento paralelo de tabelas: Um** e **Global → Carregamento de Dados → Número máximo de avaliações simultâneas: 2** (D50).
- Resultado: as 7 visões carregadas.

**Página Carteira** (`powerbi/monitor_recebiveis.pbix`):

- Formatos: colunas `pct_*` e `taxa_distrato` como porcentagem; valores em R$.
- Gráfico de colunas: saldo vencido e PDD por faixa de atraso (sem "a vencer"), faixas ordenadas por `ordem_faixa`.
- Medidas DAX em `gold vw_aging_carteira`: `Saldo Aberto`, `Saldo Vencido` (CALCULATE, faixa ≠ a vencer), `% Vencido`, `Saldo Over 90` (CALCULATE, ordem_faixa ≥ 4), `% Over 90`, `PDD`, `% PDD`.
- Cartões trocados de colunas da `vw_kpis_carteira` para as medidas: assim respondem às segmentações de UF e fase da obra (D51). Distrato segue com o total da carteira.

**Página Safras:**

- Gráfico de linhas: curva ever 90 por meses de vida, uma linha por ano de safra.
- Medida `% Ever 90 Safra = DIVIDE(SUM(saldo_ever90), SUM(valor_safra))`: somar `pct_ever90` das safras mensais inflaria o percentual anual; a razão de somas dá a média ponderada correta (D52).
- Matriz safra × 6/12/24/36 meses com formatação condicional (verde → vermelho).

**Páginas Recebimento e Mercado CRI:** curva previsto × recebido × projetado (2024–2028); saldo por indexador (área), `% Saldo em Atraso` por classe (medida), spread mediano sênior (IPCA+ e CDI+, em pontos percentuais) e composição do lastro.

**Problema de qualidade encontrado pelo gráfico de lastro:** salto para ~R$ 15 trilhões em "outros créditos" em ago/2025 e ~R$ 1 tri de set a dez/2025. Investigação (`silver.cri_informe` × saldo das séries):

| ref. | certificado | securitizadora | outros (R$ bi) | saldo dos certificados (R$ bi) |
|---|---|---|---|---|
| 2025-08 | BRAPCSCRII38 | OPEA Securitizadora | 435,12 | 0,0229 |
| 2025-08 | BRAPCSCRI812 | OPEA Securitizadora | 435,12 | 0,0143 |
| 2025-11 | BRAPCSCRIIO4 | OPEA Securitizadora | 435,12 | 0,1157 |
| … | (vários CRIs da mesma securitizadora, mesmo valor) | | | |

**Leitura:** o mesmo valor de R$ 435,12 bi repetido em vários CRIs e meses — provável total da securitizadora preenchido no campo de cada CRI. Erro de preenchimento na fonte.

**Tratamento (D53):** a silver continua fiel à fonte; `gold.vw_cri_lastro` exclui informes com créditos acima de R$ 1 bi **e** de 20× o saldo dos certificados no mês, e expõe `informes_excluidos` e `creditos_excluidos` para transparência. Conferência: bloco 7 de [`sql/99_checks/08_gold.sql`](../sql/99_checks/08_gold.sql). Testado em Postgres local.

**Resultado da regra no Supabase (créditos em R$ bi):**

| ref. | informes | excluídos | créditos excluídos | créditos considerados |
|---|---|---|---|---|
| 2025-07 | 2.213 | 11 | 14,93 | 181,76 |
| 2025-08 | 2.187 | 48 | 15.247,71 | 195,69 |
| 2025-09 | 2.243 | 15 | 888,98 | 199,00 |
| 2025-12 | 2.310 | 15 | 888,92 | 208,93 |
| 2026-01 | 2.302 | 9 | 13,25 | 192,72 |
| 2026-08 | 2.388 | 13 | 18,86 | 191,27 |
| 2026-10 | 2.445 | 0 | — | 148,39 |
| 2026-11 | **1** | 0 | — | 0,00 |

- Os saltos de ago–dez/2025 saíram; os créditos considerados ficam entre R$ 145 e 217 bi, sem descontinuidade.
- Correção de expectativa: eu havia estimado ~R$ 60 bi com base no perfil do passo 7 (ver correção abaixo).
- Fora do episódio de 2025, a regra exclui ~13 informes por mês (~R$ 19 bi) — CRIs cujo lastro declarado é mais de 20× o saldo dos certificados. Mantidos fora por consistência; ponto para revisão futura.
- **Novo achado:** a referência 2026-11 tem só **1 informe** (entrega do mês ainda em andamento na CVM) e apareceria como queda para zero nos gráficos.

**Tratamento (D54):** `gold.vw_cri_meses_completos` — mês considerado completo quando tem pelo menos 50% do maior número de informes já entregue. `vw_painel_cri`, `vw_cri_lastro` e `vw_referencia_captacao` usam só meses completos.

**Conferência total × categorias (gold.vw_cri_lastro, R$ bi):**

| ref. | total | soma das categorias | outros | aquisição de imóveis |
|---|---|---|---|---|
| 2025-10 | 202,58 | 202,63 | 113,86 | 33,70 |
| 2026-10 | 148,39 | 148,39 | 45,65 | 41,80 |

**Correção de registro:** o total **é igual** à soma das categorias — a explicação anotada antes ("total maior que a soma das categorias") estava errada. A diferença em relação aos ~R$ 62 bi do perfil do passo 7 vem de outro motivo: aquele perfil usou a referência out/2026 quando a CVM ainda não tinha recebido todos os informes do mês (mesmo fenômeno que levou à D54). Pela mesma razão, a leitura "aquisição de imóveis ≈ 59% do lastro" do passo 7 não vale: com o mês completo, aquisição de imóveis é ~28% e "outros" ~31% (out/2026).

**Página Captação** (`gold.vw_referencia_captacao`, CRI sênior, último mês completo da CVM):

| indexador | spread p25 | spread mediano | spread p75 | indexador % a.a. | custo total % a.a. |
|---|---|---|---|---|---|
| CDI | 2,00 | 3,50 | 4,62 | 13,65 | 17,63 |
| IPCA | 7,64 | 9,30 | 11,00 | 4,63 (12 meses) | 14,36 |

Linha de total desligada (somar spreads não tem significado).

**Planilha de captações atualizada com essas taxas** (pendência P1): IPCA 12m 4,63% · CDI 13,65% · CRI IPCA+ 9,30% · CRI CDI+ 3,50% · dívida CDI+ 2,80% (premissa). 1.539 fórmulas, 0 erros.

| Estrutura | Custo efetivo a.a. | Custo real a.a. | Equivalente CDI+ | VPL a CDI (R$ mi) | Ranking |
|---|---|---|---|---|---|
| CRI IPCA+ | 15,37% | 10,26% | 1,51% | −3,9 | 1 |
| Dívida bancária CDI+ | 18,03% | 12,80% | 3,85% | −9,2 | 2 |
| CRI CDI+ | 18,74% | 13,49% | 4,48% | −10,8 | 3 |

Diferença entre a mais cara e a mais barata: 338 bps a.a. Na aba Cenários, a dívida bancária só passa a ser a mais barata com CDI em 10–11,5% e IPCA a partir de 4–6%.

**Refinamento das páginas (textos explicativos):** cada página ganha título, subtítulo "Posição em 31/10/2026 · dados ilustrativos (carteira sintética)", caixa "O que esta página mostra" (indicadores, gráficos, filtros, premissas) e rodapé "Projeto independente de estudo, sem vínculo com a MRV&CO".

**Correção da curva de safra no Power BI:** com `safra_ano` na legenda, as idades mais altas de cada ano reuniam só as primeiras safras mensais (ex.: aos 68 meses, só jan/2021), gerando picos e quedas — impossíveis numa métrica acumulada como o ever 90. A medida `% Ever 90 Safra` passou a exibir o ponto apenas quando **todas** as safras mensais do ano já atingiram a idade (D55). 1ª tentativa com corte de 50% ainda deixava quedas no fim das curvas; com 100%, as curvas ficam monótonas e terminam na última idade observada por completo (2021: 58 meses; 2022: 46; 2023: 34; 2024: 22).

```dax
% Ever 90 Safra =
VAR SafrasNoAno = CALCULATE(DISTINCTCOUNT('gold vw_inadimplencia_safra'[safra]),
                            REMOVEFILTERS('gold vw_inadimplencia_safra'[meses_de_vida]))
VAR SafrasNaIdade = DISTINCTCOUNT('gold vw_inadimplencia_safra'[safra])
RETURN IF(SafrasNaIdade >= 1 * SafrasNoAno,
          DIVIDE(SUM('gold vw_inadimplencia_safra'[saldo_ever90]),
                 SUM('gold vw_inadimplencia_safra'[valor_safra])))
```

**Página Recebimento — ajustes de visual:** previsto movido do eixo secundário para o principal (escalas diferentes faziam a linha parecer abaixo do recebido), rótulos de dados desligados, séries renomeadas (Recebido, Projetado, Previsto), eixo em R$ milhões.

**Correção na gold (D56):** com a escala única, o previsto ficava ~20% acima do projetado, e não os ~9% esperados pela taxa de recebimento. Causa: `valor_previsto` somava **todas** as parcelas do mês, inclusive as **canceladas por distrato antes do vencimento** e as **já pagas antecipadamente**. Novo conceito: previsto = o que ainda estava a receber no vencimento.

Teste local (R$ mil):

| mês | tipo | previsto | recebido | projetado | razão |
|---|---|---|---|---|---|
| 2025-01 | realizado | 1.293 | 1.545 | — | 1,195 |
| 2026-06 | realizado | 1.880 | 1.797 | — | 0,956 |
| 2026-11 | projetado | 1.903 | — | 1.732 | 0,910 |
| 2028-06 | projetado | 1.267 | — | 1.154 | 0,910 |

Nos meses projetados a razão é exatamente a taxa de recebimento (0,91). Nos realizados, recebido acima do previsto reflete quitações antecipadas e recuperação de atrasos, que entram no caixa do mês do pagamento.

**Página Mercado CRI — investigação de saldo:**

Saldo total por mês (`gold.vw_painel_cri`, R$ bi): estável entre 114 e 138 em 2024, **248 em dez/2024 e 251 em jan/2025**, volta a 143 em fev/2025; e salto de 170 para **196 em set/2026**, com atraso indo de 11 para **26 e 31**.

| caso | evidência | leitura |
|---|---|---|
| BRIMWLCRICO0 (Sênior, série 1) | saldo de **0,11 → 109,11 bi** em dez/2024, mesma quantidade (100 mil certificados), volta depois | erro de unidade na fonte (~×1.000) |
| séries BRBSCS (Brazilian Securities) | em set/2026 saem de **0,00 para 1–4 bi** com **4 a 16 certificados** (R$ 100–300 mi por certificado); número de série e classe mudam entre meses | erro de preenchimento |

**Revisão de premissa (passo 7, D31):** as séries BRBSCS subordinadas com IGP-M + 32% a 77% foram lidas como "subordinadas legítimas". Com o saldo saindo do zero e o valor unitário fora da realidade, a leitura mais provável passa a ser **erro de preenchimento**, inclusive da taxa. A regra `taxa_valida` (spread 0–100%) segue válida; essas séries agora saem das análises pela regra de saldo abaixo.

**Tratamento (D57):** `gold.vw_cri_serie_consistencia` marca a série-mês com saldo > R$ 500 mi como inconsistente quando (a) o saldo passa de 20× a mediana da própria série ou (b) o valor por certificado passa de R$ 50 mi. `vw_painel_cri` e `vw_referencia_captacao` usam só séries consistentes; o painel ganha `series_excluidas` e `saldo_excluido`. Testado em Postgres local com casos iguais aos encontrados (salto ×1.000, valor unitário de R$ 200 mi, série grande legítima mantida). Conferência: bloco 8 de [`sql/99_checks/08_gold.sql`](../sql/99_checks/08_gold.sql).

**Resultado da regra D57 no Supabase (R$ bi):**

| ref. | séries excluídas | saldo excluído | saldo considerado | atraso |
|---|---|---|---|---|
| 2024-11 | 0 | — | 137,8 | 5,1 |
| 2024-12 | 1 | 109,1 | 139,0 | 4,4 |
| 2025-01 | 1 | 109,1 | 141,7 | 6,7 |
| 2025-08 a 2026-08 | 1 por mês | 1,7–2,1 | 152–168 | 8,5–18,8 |
| 2026-09 | 15 | 22,7 | 173,8 | 17,2 |
| 2026-10 | 14 | 20,0 | 174,4 | 17,1 |

- Saldo do mercado agora cresce de forma contínua (114 → 174 bi), sem os saltos.
- **Ponto em aberto:** o saldo em atraso ainda oscila em meses isolados (ex.: 18,8 bi em dez/2025 e 8,8 bi em jan/2026) e sobe para ~17 bi em set–out/2026. Pode ser série grande entrando e saindo do status "em atraso" (comportamento real) ou preenchimento residual abaixo dos limites da regra. Mantido como está e sinalizado no texto da página; candidato a revisão futura.

**Página Mercado CRI — revisão de valor:** a composição do lastro (com "Outros" como maior fatia) não responde a nenhuma pergunta da área. Ajustes de visual também registrados: eixos Y com valores; hierarquia de datas mantida no gráfico de atraso (trimestre/ano suaviza a oscilação mensal); no lastro, a agregação anual somava saldos de 12 meses (estoque) — evitado.

**Nova visão (D58):** `gold.vw_cri_inadimplencia_lastro` — cada informe classificado pelo **lastro predominante** (categoria de crédito de maior valor) e cálculo de `% não pagos` e `% over 90` (não pagos há mais de 90 dias ÷ a vencer + não pagos), com as regras D53 e D54. Objetivo: comparar a carteira de pró-soluto (% over 90 de 2,50%) com os lastros de CRI de **incorporação** e **aquisição de imóveis**, os mais parecidos com o pró-soluto. Conferência: bloco 9 de [`sql/99_checks/08_gold.sql`](../sql/99_checks/08_gold.sql). Testado em Postgres local (incluindo correção de nome de coluna ambíguo com `silver.cri_informe.tipo_lastro`).

**Resultado no Supabase (out/2026):**

| lastro predominante | informes | carteira (R$ bi) | % não pagos | % over 90 |
|---|---|---|---|---|
| Sem informação | 1.135 | 112,4 | 3,63 | 2,97 |
| Outros | 359 | 45,0 | 0,57 | 0,45 |
| Aquisição de imóveis | 405 | 41,6 | 1,68 | 1,68 |
| **Incorporação** | 271 | 27,5 | 5,16 | **4,75** |
| Multipropriedade | 33 | 12,5 | 0,19 | 0,05 |
| Aluguéis | 100 | 10,4 | 0,02 | 0,02 |
| Home equity | 95 | 7,1 | 3,05 | 2,24 |
| Loteamento | 47 | 3,4 | 0,45 | 0,22 |
| *Carteira de pró-soluto (referência)* | | *0,05* | | ***2,50*** |

**Leitura:** a carteira de pró-soluto (2,50% over 90) fica entre os lastros de **aquisição de imóveis** (1,68% — em geral financiamentos com alienação fiduciária do imóvel pronto) e de **incorporação** (4,75% — recebíveis de obra, mais arriscados). Aluguéis e multipropriedade quase não têm atraso. Quase metade dos informes (1.135) não preenche a natureza dos créditos ("Sem informação"); o grupo fica fora do gráfico e é citado no texto da página.

**Gráfico novo na página Mercado CRI:** barras de `% Over 90 Lastro` por lastro predominante (out/2026, sem "Sem informação") com linha constante da carteira de pró-soluto.

- Medida `% Over 90 Lastro = DIVIDE(SUM(nao_pagos_over90), SUM(carteira_total))`.
- **Ocorrência:** a linha constante com `fx = [% Over 90]` mostrou **1,62%** em vez de 2,50% — a medida sofria filtro de contexto no visual.
- **Correção:** medida `% Over 90 Carteira Total = CALCULATE([% Over 90], REMOVEFILTERS('gold vw_aging_carteira'))` → linha em 2,50%. Ponto para revisão futura: conferir na Exibição de Modelo se há relação criada automaticamente entre tabelas da gold.

**Publicação:** relatório publicado no Power BI Service e link público gerado em **Arquivo → Incorporar → Publicar na Web (público)**. Link adicionado ao README. Página Captação mantida com tabela de referência + texto explicativo.

✅ Passo concluído: painel Power BI com 5 páginas (Carteira, Safras, Recebimento, Mercado CRI, Captação) e página de explicação.

**Telas e design no repositório:** capturas das 5 páginas em `docs/img/` (exibidas no README); tema (`tema_relatorio.json`) e planos de fundo SVG de cada página em `powerbi/design/`. A logo da MRV não foi versionada (marca de terceiro).

**Arquivo do painel:** `powerbi/monitor_recebiveis.pbix` versionado (commit `1197b24`). O arquivo guarda o endereço e o usuário da conexão, não a senha.
