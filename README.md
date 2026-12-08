# Monitor de Recebíveis Imobiliários e CRIs

Projeto de dados que simula a rotina de uma área de **Operações Financeiras** de uma incorporadora: monitoramento da carteira de recebíveis, inadimplência, curva de recebimento, comparação de estruturas de captação e acompanhamento de CRIs do mercado.

> Construção documentada passo a passo no [diário de bordo](docs/05_diario_de_bordo.md).

## Painel Power BI

**[▶ Abrir o painel interativo](https://app.powerbi.com/view?r=eyJrIjoiNGJjZTVmNTYtMTEzZC00YWIwLTg2NzYtYTg0OTM4ZmU2YTNkIiwidCI6IjgzOWQ5ZjNiLWUxYzMtNGFiMy05Y2U3LTZmOTQzMjkwMTQ4MiJ9)** (link público, sem login)

| Página | Pergunta que responde |
|---|---|
| **Carteira** | Quanto há a receber, quanto está vencido, há quanto tempo e qual a provisão (PDD)? |
| **Safras** | As vendas de cada ano estão se comportando melhor ou pior na mesma idade (ever 90)? |
| **Recebimento** | Quanto estava previsto, quanto entrou e quanto deve entrar nos próximos meses? |
| **Mercado CRI** | Como evoluem saldo, atraso e spread dos CRIs, e como a carteira se compara aos lastros do mercado? |
| **Captação** | Quanto custa hoje captar via CRI sênior (IPCA+ e CDI+)? |

### Telas

| Carteira | Safras |
|---|---|
| ![Carteira](docs/img/01_carteira.png) | ![Safras](docs/img/02_safras.png) |
| **Recebimento** | **Mercado CRI** |
| ![Recebimento](docs/img/03_recebimento.png) | ![Mercado CRI](docs/img/04_mercado_cri.png) |
| **Captação** | |
| ![Captação](docs/img/05_captacao.png) | |

Tema e planos de fundo do painel: [`powerbi/design/`](powerbi/design/).

> Dados da carteira são **ilustrativos** (carteira sintética). Dados de CRI (CVM) e de indicadores (Banco Central) são públicos e reais. Projeto independente de estudo, sem vínculo com a MRV&CO.

## Arquitetura

```
Fontes                     Supabase (Postgres)                    Consumo
──────────────             ─────────────────────────────────      ─────────────
API SGS (BCB)   ─┐         bronze  → dados brutos                 Power BI
CVM – CRI       ─┼─ Python silver  → dados tipados e tratados  →  Excel
Carteira sint.  ─┘         gold    → dados para análise           Relatório
```

## Documentação

| Documento | Conteúdo |
|---|---|
| [Visão geral](docs/00_visao_geral.md) | Contexto, escopo e relação vaga × entregas |
| [Arquitetura](docs/01_arquitetura.md) | Camadas, tabelas previstas, conexão e organização do SQL |
| [Fontes de dados](docs/02_fontes_de_dados.md) | BCB (SGS), CVM (CRI) e carteira sintética |
| [Dicionário de dados](docs/03_dicionario_de_dados.md) | Colunas e tipos de cada tabela |
| [Decisões](docs/04_decisoes.md) | Escolhas técnicas e motivos |
| [Diário de bordo](docs/05_diario_de_bordo.md) | Passo a passo, consultas executadas e problemas resolvidos |

## Roadmap

- [x] Camadas bronze, silver e gold + log de cargas
- [x] Estrutura do repositório e documentação
- [x] Ambiente Python e conexão com o Supabase
- [x] Ingestão: indicadores do Banco Central (SGS)
- [x] Silver: indicadores tipados e validados (5 séries, 7.055 linhas)
- [x] Ingestão: Informe Mensal de CRI (CVM) — 288.532 linhas, 2024–2026
- [x] Silver: CRIs tipados, deduplicados e com taxa decomposta (>99% do saldo)
- [x] Geração da carteira sintética (5.000 contratos, ~240 mil parcelas)
- [x] Pipeline de reconstrução completa (`src/pipeline.py`)
- [x] Silver: carteira (aging, atraso, encargos, safra)
- [x] Camada gold: aging, PDD, safra, curva de recebimento, painel CRI, referência de captação
- [x] Curva de recebimento (previsto × recebido × projetado) — implementada em SQL na gold (`vw_curva_recebimento`)
- [ ] Comparação de captações (Excel) — 🔄 em andamento
- [ ] Power Pivot: modelo de dados, DAX e tabelas dinâmicas da carteira — 🔄 em andamento
- [x] Painel Power BI publicado (5 páginas)
- [ ] Testes de qualidade e automação
- [ ] Relatório de achados

## Pendências

| # | Item | Próximo passo |
|---|---|---|
| P1 | Planilha de captações | taxas reais já aplicadas (08/12); falta abrir no Excel e conferir as abas Comparativo e Cenários |
| P2 | Power Pivot da carteira | ativar o suplemento Power Pivot, criar `excel/carteira_power_pivot.xlsx` e seguir [`excel/power_pivot.md`](excel/power_pivot.md) (passo 12.2) |

## Estrutura

```
├── docs/              # documentação do projeto
├── sql/
│   ├── 00_setup/      # schemas e tabelas de controle
│   ├── 01_bronze/     # tabelas brutas
│   ├── 02_silver/     # tabelas tratadas
│   ├── 03_gold/       # views e materialized views analíticas
│   └── 99_checks/     # consultas de verificação
├── src/
│   ├── ingestao/      # extração das fontes → bronze
│   ├── transformacao/ # aplicar_sql.py, atualizar_silver.py
│   ├── geracao/       # carteira_sintetica.py
│   ├── modelagem/     # curva de recebimento
│   ├── pipeline.py    # reconstrução completa do banco
│   ├── db.py          # conexão com o Supabase + registro no etl_log
│   └── test_conexao.py
├── tests/             # testes de qualidade de dados
├── notebooks/         # análises exploratórias
├── excel/             # comparacao_captacoes.xlsx, carteira_power_pivot.xlsx, power_pivot.md
├── powerbi/           # monitor_recebiveis.pbix, design/ (tema e fundos)
├── relatorios/        # relatório de achados
└── data/              # arquivos locais (ignorado no git)
```

## Stack

Python · SQL (Postgres/Supabase) · Excel · Power BI

## Como executar

```powershell
pip install -r requirements.txt
copy .env.example .env          # preencha SUPABASE_DB_URL
python src/test_conexao.py
```

Os scripts da pasta `sql/` são executados em ordem numérica (SQL Editor do Supabase ou `python -m src.transformacao.aplicar_sql <arquivo>`).

Pipeline completo (banco vazio → bronze → silver), em um comando:

```powershell
python -m src.pipeline                  # sql, bcb, cvm, silver, carteira
python -m src.pipeline silver carteira  # só as etapas informadas
```

## Segurança

- Credenciais apenas no `.env` (fora do versionamento).
- RLS ativo em todas as tabelas: nada fica exposto pela API pública do Supabase.
