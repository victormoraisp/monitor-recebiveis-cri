# Carteira de pró-soluto no Power Pivot

Planilha `excel/carteira_power_pivot.xlsx`: modelo de dados (Power Pivot) com medidas DAX e tabelas/gráficos dinâmicos sobre a carteira sintética.

## 1. Base de dados

```powershell
python -m src.excel.exportar_base_powerpivot
```

Gera em `excel/dados/` (fora do git, ~15 MB) os CSVs do modelo estrela:

| Tabela | Tipo | Linhas | Chave | Conteúdo |
|---|---|---|---|---|
| `fParcelas` | fato | ~240 mil | `id_contrato` + `numero_parcela` | vencimento, pagamento, valores, status, dias de atraso, faixa, em aberto (1/0) |
| `dContratos` | dimensão | 5.000 | `id_contrato` | empreendimento, cidade, UF, safra, fase da obra, status |
| `dCalendario` | dimensão | 4.017 | `Data` | ano, trimestre, mês (2021–2031) |
| `dFaixa` | dimensão | 7 | `faixa_aging` | ordem da faixa e % de PDD |

Formato: separador `;`, decimal `,`, datas `aaaa-mm-dd`, UTF-8.

## 2. Modelo

```
dCalendario[Data] 1 ──── * fParcelas[data_vencimento]   (ativa)
dCalendario[Data] 1 ┈┈┈┈ * fParcelas[data_pagamento]    (inativa → USERELATIONSHIP)
dContratos[id_contrato] 1 ──── * fParcelas[id_contrato]
dFaixa[faixa_aging]     1 ──── * fParcelas[faixa_aging]
```

- `dCalendario` marcada como **tabela de datas** (coluna `Data`).
- `dFaixa[faixa_aging]` classificada por `dFaixa[ordem]`; `dCalendario[MesNome]` por `dCalendario[MesNumero]`.

## 3. Medidas DAX

Criadas na área de cálculo de `fParcelas`. No Excel em português o separador de argumentos costuma ser `;`; se o Power Pivot recusar, troque por `,` (no Power BI é sempre `,`).

| Medida | Fórmula | Conceito |
|---|---|---|
| Saldo Aberto | `=CALCULATE(SUM(fParcelas[valor_corrigido]); fParcelas[em_aberto] = 1)` | CALCULATE com filtro |
| Saldo Vencido | `=CALCULATE(SUM(fParcelas[valor_corrigido]); fParcelas[status] = "vencida")` | CALCULATE com filtro de texto |
| % Vencido | `=DIVIDE([Saldo Vencido]; [Saldo Aberto])` | DIVIDE (protege divisão por zero) |
| Saldo Over 90 | `=CALCULATE([Saldo Vencido]; fParcelas[dias_atraso] > 90)` | CALCULATE sobre outra medida |
| % Over 90 | `=DIVIDE([Saldo Over 90]; [Saldo Aberto])` | |
| PDD | `=CALCULATE(SUMX(fParcelas; fParcelas[valor_corrigido] * RELATED(dFaixa[pct_pdd])); fParcelas[em_aberto] = 1)` | SUMX + RELATED (iterador e relação) |
| % PDD | `=DIVIDE([PDD]; [Saldo Aberto])` | |
| % do Saldo Total | `=DIVIDE([Saldo Aberto]; CALCULATE([Saldo Aberto]; ALL(dFaixa)))` | ALL (remove o filtro da faixa) |
| Previsto | `=SUM(fParcelas[valor_corrigido])` | usa a relação ativa (vencimento) |
| Recebido no Mês | `=CALCULATE(SUM(fParcelas[valor_pago]); USERELATIONSHIP(fParcelas[data_pagamento]; dCalendario[Data]))` | USERELATIONSHIP (relação inativa) |
| % Recebido | `=DIVIDE([Recebido no Mês]; [Previsto])` | |
| Contratos | `=DISTINCTCOUNT(dContratos[id_contrato])` | |
| Contratos Distratados | `=CALCULATE([Contratos]; dContratos[status_contrato] = "distratado")` | |
| Taxa de Distrato | `=DIVIDE([Contratos Distratados]; [Contratos])` | |

## 4. Tabelas e gráficos dinâmicos

| Aba | Linhas | Colunas | Valores | Gráfico |
|---|---|---|---|---|
| Aging | `dFaixa[faixa_aging]` | `dContratos[fase_obra]` | Saldo Aberto, % do Saldo Total, PDD | colunas empilhadas |
| Recebimento | `dCalendario[Ano]`, `dCalendario[MesNome]` | — | Previsto, Recebido no Mês, % Recebido | combinado: colunas + linha (% no eixo secundário) |
| Safras | `dContratos[safra]` (agrupada por ano) | — | Contratos, Taxa de Distrato, % Vencido, % Over 90 | colunas |

Segmentações (conectadas às três tabelas): `dContratos[uf]` e `dContratos[fase_obra]`.

## 5. Conferência

Os totais devem bater com `gold.vw_kpis_carteira`: Saldo Aberto, Saldo Vencido, % Vencido, Saldo Over 90 e PDD.
