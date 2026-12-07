# Arquitetura

## Fluxo de dados

```
Fontes                     Supabase (Postgres)                    Consumo
──────────────             ─────────────────────────────────      ─────────────
API SGS (BCB)   ─┐         bronze  → dados brutos                 Power BI
CVM – CRI       ─┼─ Python silver  → dados tipados e tratados  →  Excel
Carteira sint.  ─┘         gold    → dados para análise           Relatório
```

## Camadas (medalhão)

| Camada | Regra | Exemplo |
|---|---|---|
| **bronze** | Dado exatamente como veio da fonte, com data de carga e origem. Nada é alterado. | `bronze.bcb_series_raw` (JSON da API) |
| **silver** | Tipos corretos, datas padronizadas, deduplicação, chaves e validações. | `silver.indicadores` |
| **gold** | Tabelas e views prontas para análise, com regras de negócio aplicadas. | `gold.vw_aging_carteira` |

## Tabelas previstas

| Camada | Objeto | Status |
|---|---|---|
| bronze | `etl_log` | ✅ criada |
| bronze | `bcb_series_raw` | ✅ carregada (4 séries, desde 2019) |
| bronze | `cvm_cri_geral`, `cvm_cri_creditos`, `cvm_cri_classe` | ✅ 288.532 linhas (2024–2026), ~105 MB |
| bronze | `carteira_contratos_raw`, `carteira_parcelas_raw` | ✅ 5.000 contratos, ~240 mil parcelas |
| silver | `series_bcb`, `indicadores` + função `atualizar_indicadores()` | ✅ 5 séries, 7.055 linhas, testes aprovados |
| silver | `cri_informe`, `cri_serie` + função `atualizar_cri()` | ✅ 73.501 informes, 140.674 séries, taxa válida em >99% do saldo |
| silver | `carteira_contratos`, `carteira_parcelas` + função `atualizar_carteira()` | ✅ 5.000 contratos, 239.820 parcelas, testes zerados |
| gold | `vw_aging_carteira`, `vw_kpis_carteira`, `vw_inadimplencia_safra`, `vw_curva_recebimento`, `vw_painel_cri`, `vw_cri_lastro`, `vw_referencia_captacao` | 🔄 scripts prontos e testados localmente |

## Conexão

- Python e Power BI conectam direto no Postgres via **Session pooler** do Supabase (compatível com IPv4).
- A API REST pública do Supabase não é usada pelo projeto.

## Organização dos scripts SQL

Scripts numerados e idempotentes (`if not exists`), executados em ordem:

```
sql/
├── 00_setup/    # schemas, tabelas de controle
├── 01_bronze/   # tabelas brutas
├── 02_silver/   # tabelas tratadas
├── 03_gold/     # views analíticas
└── 99_checks/   # consultas de verificação e qualidade
```
