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
| CDI (% a.d.) | 12 | Diária | ✅ idêntico à Selic efetiva e 0,10 p.p. abaixo da Selic meta |
| Selic efetiva/over (% a.d.) | 11 | Diária | ✅ página oficial (`dadosabertos.bcb.gov.br/dataset/11-taxa-de-juros---selic`) |
| Selic meta Copom (% a.a.) | 432 | Diária (dias corridos) | ✅ CDI = meta − 0,10 p.p. em todos os anos (2019–2026) |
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
- **Formato:** cada zip anual traz 11 CSVs (`;`, latin-1). O projeto usa `geral`, `creditos` e `classe`.
- **Chave do informe:** `CNPJ_Emissora` + `Codigo_Identificacao_Certificado` + `Data_Referencia` + `Versao` (reenvios geram nova versão).
- **Uso no projeto:** painel de CRIs do mercado (saldo, inadimplência, pré-pagamento por emissão).

Página: https://dados.cvm.gov.br/dataset/securit-doc-inf_mensal_cri

## 3. Carteira sintética

- Dados internos de carteira de incorporadoras não são públicos.
- Contratos, parcelas e pagamentos de clientes fictícios são gerados em Python (`src/geracao`), com regras de atraso, pré-pagamento e distratos parametrizáveis.
- Permite calcular aging, roll rate, inadimplência por safra e curva de recebimento.
- Regras e calibração: ver diário de bordo (passo 8) e decisões D32 a D35.
