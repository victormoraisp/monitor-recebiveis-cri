# Monitor de Recebíveis Imobiliários e CRIs

Projeto de dados que simula a rotina de uma área de **Operações Financeiras** de uma incorporadora: monitoramento da carteira de recebíveis, inadimplência, curva de recebimento, comparação de estruturas de captação e acompanhamento de CRIs do mercado.

> 🚧 Em construção.

## Arquitetura

```
Fontes                     Supabase (Postgres)                    Consumo
──────────────             ─────────────────────────────────      ─────────────
API SGS (BCB)   ─┐         bronze  → dados brutos                 Power BI
CVM – CRI       ─┼─ Python silver  → dados tipados e tratados  →  Excel
Carteira sint.  ─┘         gold    → dados para análise
```

| Camada | Conteúdo |
|---|---|
| **bronze** | Dados como recebidos da fonte + `etl_log` (rastreabilidade das cargas) |
| **silver** | Tipos corretos, datas padronizadas, deduplicação, chaves |
| **gold** | Views analíticas: aging, inadimplência por safra, curva de recebimento, painel de CRIs |

## Fontes de dados

- **Banco Central – API SGS**: IPCA, CDI, Selic, INCC.
- **CVM – Dados Abertos**: Informe Mensal de CRI das securitizadoras.
- **Carteira sintética**: contratos e parcelas de clientes fictícios gerados em Python.

## Stack

Python · SQL (Postgres/Supabase) · Excel · Power BI

## Como executar

```bash
python -m venv .venv
.venv\Scripts\activate          # Windows
pip install -r requirements.txt
copy .env.example .env          # preencha SUPABASE_DB_URL
python src/test_conexao.py
```

Os scripts SQL da pasta `sql/` devem ser executados em ordem no SQL Editor do Supabase.

## Segurança

- Credenciais apenas no `.env` (fora do versionamento).
- RLS ativo em todas as tabelas: nada fica exposto pela API pública do Supabase.

## Estrutura

```
├── sql/          # DDL e views (versionamento do banco)
├── src/          # ETL e modelagem em Python
├── notebooks/    # análises exploratórias
└── data/         # arquivos locais (ignorado no git)
```
