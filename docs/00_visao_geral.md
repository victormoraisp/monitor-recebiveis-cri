# Visão geral

## Contexto

Projeto construído como estudo aplicado para a vaga de **Analista de Operações Financeiras Sênior (foco em dados)** da MRV&CO, na Diretoria de Finanças e RI.

O objetivo é reproduzir, em escala reduzida, a rotina da área: estruturar dados, monitorar a carteira de recebíveis, medir inadimplência e risco, modelar a curva de recebimento, comparar estruturas de captação e manter painéis da carteira e dos CRIs.

## Responsabilidades da vaga × entregas do projeto

| Responsabilidade da vaga | Entrega no projeto | Onde fica |
|---|---|---|
| Estruturar e manter bancos de dados da área | Banco Postgres (Supabase) em arquitetura medalhão | `sql/` |
| Rotinas em SQL e Python para extração e tratamento | ETL das APIs do BCB e da CVM + transformações bronze → silver → gold | `src/ingestao`, `src/transformacao`, `sql/` |
| Monitorar recebíveis, inadimplência e indicadores de risco | Views de aging, roll rate e inadimplência por safra | `sql/03_gold` |
| Modelar a curva de recebimento | Modelo de fluxo esperado com cenários de atraso e pré-pagamento | `src/modelagem` |
| Comparar captações e estruturas financeiras | Planilha com fluxo, TIR e custo efetivo (CRI IPCA+ × dívida CDI+) | `excel/` |
| Relatórios, dashboards e estudos analíticos | Relatório de achados (1 página) | `relatorios/` |
| Garantir qualidade e consistência | Log de cargas, testes de qualidade e checagens SQL | `bronze.etl_log`, `tests/`, `sql/99_checks` |
| Atualizar painéis Power BI da carteira e dos CRIs | Dois painéis conectados ao Supabase | `powerbi/` |

## Escopo do MVP

1. Ingestão de indicadores (IPCA, CDI, Selic, INCC) da API SGS do Banco Central.
2. Ingestão dos Informes Mensais de CRI da CVM.
3. Geração de carteira sintética de contratos e parcelas.
4. Camada gold com indicadores de carteira e CRIs.
5. Curva de recebimento em Python.
6. Comparação de captações no Excel.
7. Painéis no Power BI.
8. Relatório de achados.
