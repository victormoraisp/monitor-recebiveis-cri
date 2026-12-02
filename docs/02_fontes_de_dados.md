# Fontes de dados

## 1. Banco Central – API SGS

- **Endereço:** `https://api.bcb.gov.br/dados/serie/bcdata.sgs.{codigo_serie}/dados?formato=json&dataInicial=dd/MM/aaaa&dataFinal=dd/MM/aaaa`
- **Últimos N valores:** `https://api.bcb.gov.br/dados/serie/bcdata.sgs.{codigo_serie}/dados/ultimos/{N}?formato=json`
- **Limite:** consultas por período limitadas a 10 anos por requisição.
- **Licença:** ODbL.
- **Uso no projeto:** correção de parcelas, custo de captações (IPCA+, CDI+) e contexto macro.

| Indicador | Código SGS | Periodicidade | Validação |
|---|---|---|---|
| IPCA (var. % mensal) | 433 | Mensal | ✅ documentação oficial |
| CDI (% a.d.) | 12 | Diária | ✅ idêntico à Selic efetiva (comportamento esperado); validação final contra a Selic meta |
| Selic efetiva/over (% a.d.) | 11 | Diária | ✅ página oficial (`dadosabertos.bcb.gov.br/dataset/11-taxa-de-juros---selic`) |
| Selic meta Copom (% a.a.) | 432 | Diária (dias corridos) | ✅ 2.892 registros = dias corridos de 01/01/2019 a 01/12/2026 |
| INCC-M (var. % mensal) | 192 | Mensal | ✅ valores mensais coerentes na primeira carga |

- **Período carregado:** a partir de 01/01/2019 (mesmo início dos Informes de CRI da CVM).
- **Filtro obrigatório:** desde 26/03/2025 a API exige filtro de datas nas séries diárias; o script sempre envia `dataInicial` e `dataFinal`.

Documentação: https://dadosabertos.bcb.gov.br/

## 2. CVM – Informe Mensal de CRI

- **Conjunto:** Securitizadoras: Documentos: Informe Mensal de CRI.
- **Arquivos:** zip anuais (2019 em diante) em `https://dados.cvm.gov.br/dados/SECURIT/DOC/INF_MENSAL_CRI/DADOS/`.
- **Atualização:** semanal.
- **Dicionário de dados:** disponível na página do conjunto.
- **Licença:** ODbL.
- **Uso no projeto:** painel de CRIs do mercado (saldo, inadimplência, pré-pagamento por emissão).

Página: https://dados.cvm.gov.br/dataset/securit-doc-inf_mensal_cri

## 3. Carteira sintética

- Dados internos de carteira de incorporadoras não são públicos.
- Contratos, parcelas e pagamentos de clientes fictícios são gerados em Python (`src/geracao`), com regras de atraso, pré-pagamento e distratos parametrizáveis.
- Permite calcular aging, roll rate, inadimplência por safra e curva de recebimento.
