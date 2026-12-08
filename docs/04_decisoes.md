# Registro de decisões

| # | Data | Decisão | Motivo |
|---|---|---|---|
| D1 | 01/12/2026 | Arquitetura medalhão (bronze, silver, gold) | Separa dado bruto, tratado e analítico; facilita auditoria e reprocessamento |
| D2 | 01/12/2026 | Supabase (Postgres) como banco | Postgres gerenciado, gratuito, com SQL Editor e conexão nativa no Power BI |
| D3 | 01/12/2026 | RLS ativo em todas as tabelas, sem políticas | Bloqueia acesso pela API pública (`anon`/`authenticated`); o dono das tabelas segue com acesso |
| D4 | 01/12/2026 | Conexão via Session pooler | Conexão direta do Supabase é IPv6; o pooler funciona em redes IPv4 |
| D5 | 01/12/2026 | Scripts SQL numerados e idempotentes | Banco reconstruível do zero, em ordem, sem erro em reexecução |
| D6 | 01/12/2026 | Carteira de clientes sintética | Dados reais de carteira não são públicos |
| D7 | 01/12/2026 | Credenciais somente em `.env` (fora do git) | Segurança; `.env.example` documenta o formato |
| D8 | 01/12/2026 | Dependências instaladas no Python global, sem ambiente virtual | Escolha do autor para simplificar o ambiente local; `requirements.txt` mantém a lista de pacotes |
| D9 | 01/12/2026 | Bronze do BCB guarda o JSON inteiro (`jsonb`), append-only | Preserva o dado original para auditoria; reprocessamento da silver sem nova chamada à API |
| D10 | 01/12/2026 | Falha em uma série não interrompe as demais; tudo vai para `etl_log` | Carga resiliente e rastreável |
| D11 | 01/12/2026 | Scripts Python executados como módulo (`python -m src.ingestao.bcb_sgs`) | Imports consistentes a partir da raiz do projeto |
| D12 | 01/12/2026 | Transformação bronze → silver feita em SQL (função `plpgsql`) | Regra de negócio fica no banco, versionada e reexecutável; demonstra SQL avançado |
| D13 | 01/12/2026 | Upsert com `distinct on` + `on conflict` | Idempotente: rodar várias vezes não duplica; correções da fonte sobrescrevem o valor |
| D14 | 01/12/2026 | Função com `search_path = ''` e nomes qualificados | Recomendação de segurança do Supabase para funções |
| D15 | 01/12/2026 | Inclusão da Selic meta (SGS 432) | A regra de mercado "CDI ≈ Selic − 0,10 p.p." usa a Selic meta; a série 11 é a Selic efetiva, que anda junto com o CDI |
| D16 | 01/12/2026 | Mudanças em tabelas existentes via script incremental (`02_add_selic_meta.sql`) | Histórico de alterações do banco fica rastreável, como uma migração |
| D17 | 01/12/2026 | Nova periodicidade `diaria_corrida` | A Selic meta (432) é publicada todos os dias, inclusive fins de semana; o teste de "série diária em fim de semana" vale só para séries de dias úteis |
| D18 | 01/12/2026 | Bronze da CVM com 3 dos 11 arquivos (`geral`, `creditos`, `classe`) | São os que cobrem identificação, aging/inadimplência/pré-pagamento e taxa/saldo das séries; `carteira` está vazio e outros não entram no MVP |
| D19 | 01/12/2026 | Recorte de colunas e anos (2024–2026) | Limite de 500 MB do plano gratuito do Supabase; colunas 0% preenchidas ou fora do escopo ficam de fora |
| D20 | 01/12/2026 | Recarga da CVM por ano (delete + insert na mesma transação) | A CVM atualiza os arquivos semanalmente; recarregar o ano mantém a bronze igual à fonte, sem duplicar |
| D21 | 01/12/2026 | Bronze da CVM com todas as colunas como texto | Dado preservado como veio; conversão de números, datas e da taxa em texto livre fica na silver |
| D22 | 01/12/2026 | Leitura dos CSVs da CVM com fallback `quoting=QUOTE_NONE` | Aspas sem fechamento em texto livre quebram a leitura; a CVM não usa aspas como delimitador, e linhas com colunas a mais continuam gerando erro |
| D23 | 01/12/2026 | `cri_informe`: versão mais recente por certificado e mês | Reenvios substituem o informe anterior |
| D24 | 01/12/2026 | `cri_serie`: entre linhas repetidas da mesma série/mês, prefere saldo > 0, ISIN válido, maior saldo; registra `qtd_linhas_origem` | Duplicidades são erros de preenchimento (linhas zeradas, ISIN `00000`); regra determinística e auditável |
| D25 | 01/12/2026 | Silver da CVM com recarga completa (`truncate` + `insert`) | A bronze é recarregada por ano; reconstruir a silver inteira é simples, rápido (~220 mil linhas) e evita sobras |
| D26 | 01/12/2026 | Taxa decomposta por expressões regulares em SQL, mantendo o texto original | Texto livre sem padrão; regras documentadas e testadas; casos não reconhecidos ficam como `OUTRO` para revisão |
| D27 | 01/12/2026 | Conversões com `to_num` / `to_dt` que devolvem nulo em vez de erro | Um valor mal digitado não derruba a carga; o teste de qualidade conta as conversões que falharam |
| D28 | 01/12/2026 | Revisão do parsing de taxa: percentual de qualquer indexador removido, número após `+`, `NAO_INFORMADO` para texto só com número (fração < 1 × 100), spread 0 para indexador puro | Casos reais encontrados no teste de qualidade; textos cortados na fonte continuam `OUTRO` |
| D29 | 01/12/2026 | Scripts SQL longos e recargas da silver executados pelo Python (`aplicar_sql`, `atualizar_silver`) | O SQL Editor do Supabase tem limite de tempo de resposta; pelo Python o `statement_timeout` é controlado e cada execução fica no `etl_log` |
| D30 | 01/12/2026 | Coluna `taxa_valida` (indexador reconhecido e spread 0–30% a.a.) em vez de regras para cada erro de digitação | Casos restantes são erros na fonte com retorno decrescente; a flag separa o que é confiável para análise de taxa sem descartar o saldo |
| D31 | 01/12/2026 | `taxa_valida` = taxa lida corretamente (spread 0–100% a.a.); taxa de mercado analisada na classe Sênior | O corte de 30% (D30) excluía subordinadas legítimas com spreads altos, que concentravam ~21% do saldo; separar por classe responde melhor à pergunta de negócio |
| D32 | 07/12/2026 | Carteira sintética de pró-soluto, 5.000 contratos, perfis de risco + cadeia de atraso | Recebível típico de incorporadora do segmento econômico; gera aging, safras e curva de recebimento realistas |
| D33 | 07/12/2026 | Semente fixa (42) e substituição completa a cada geração | Resultado reprodutível por qualquer pessoa que clonar o repositório |
| D34 | 07/12/2026 | Atraso influenciado pela Selic meta real do mês | Liga a carteira ao cenário macro das séries do BCB; permite discutir efeito de juros na inadimplência |
| D35 | 07/12/2026 | Correção da parcela pelo INCC até as chaves e IPCA depois, com índices reais | Prática do mercado imobiliário; usa a silver dos indicadores |
| D36 | 07/12/2026 | Pipeline único (`src/pipeline.py`) para reconstruir o banco do zero | Após a exclusão acidental do projeto, a reconstrução passa a ser um comando; prova a reprodutibilidade do repositório |
| D37 | 07/12/2026 | Keepalives TCP na conexão e recarga da silver da CVM em duas transações | Conexão caiu em silêncio durante consulta longa no projeto novo; consultas menores e conexão "viva" evitam espera infinita |
| D38 | 07/12/2026 | `perfil_risco` fica só na bronze | É o "gabarito" da simulação; a área não conheceria esse dado, então análises e modelos não podem usá-lo |
| D39 | 07/12/2026 | Posição da carteira estritamente na data-base: nada vence "em atraso" no próprio dia e nenhum pagamento após a data-base | Regras encontradas pelos testes de consistência; garantem aging coerente |
| D40 | 07/12/2026 | Visões pesadas como materialized views, atualizadas por `gold.atualizar()` no pipeline | Power BI carrega rápido e sem risco de tempo esgotado; as leves ficam como views comuns, sempre atualizadas |
| D41 | 07/12/2026 | PDD por faixa de atraso em tabela de premissas (0,5% a vencer → 100% acima de 360 dias) | Premissa explícita e editável, inspirada na lógica de faixas da Resolução CMN 2.682; não é a política contábil de nenhuma empresa |
| D42 | 07/12/2026 | Curva de safra com duas métricas: estoque over 90 e ever 90 acumulado | O estoque oscila com curas e distratos; o ever 90 é monótono e é o padrão para comparar safras |
| D43 | 07/12/2026 | Projeção da curva de recebimento = a vencer × taxa histórica de recebimento das parcelas vencidas há mais de 180 dias | Taxa calculada só sobre parcelas "maduras", sem viés das recentes; premissa simples e auditável |
| D44 | 07/12/2026 | Planilha gerada por Python com fórmulas do Excel (não valores) | Atualizável com as taxas da gold e auditável/editável no case; premissas em azul, fórmulas em preto |
| D45 | 07/12/2026 | Três estruturas no mesmo montante/prazo/amortização (SAC, carência com juros) | Isola o efeito de indexador, spread e custos; comparação justa |
| D46 | 07/12/2026 | Cenários por aproximação de primeira ordem (indexador × spread + carregamento de custos do caso-base) | Tabelas de dados do Excel não funcionam em arquivo gerado; aproximação documentada e suficiente para mostrar a virada entre estruturas |
| D47 | 07/12/2026 | Power Pivot montado no Excel a partir de CSVs exportados (modelo estrela), com roteiro e medidas documentados | O modelo de dados não é gerável por script; importação via Power Query + relacionamentos + DAX é o fluxo real da ferramenta |
| D48 | 07/12/2026 | Duas relações com o calendário (vencimento ativa, pagamento inativa) | Previsto por vencimento e recebido por pagamento no mesmo eixo de tempo, com `USERELATIONSHIP` |
| D49 | 08/12/2026 | Materialized views com prefixo `mv_` e views comuns `vw_` por cima | O Navegador do Power BI (PostgreSQL) não exibe materialized views; os nomes `vw_*` continuam valendo para todo o consumo |
| D50 | 08/12/2026 | Power BI com carregamento sequencial (1 tabela, até 2 avaliações simultâneas) | O Session pooler do plano gratuito aceita 15 conexões; o carregamento paralelo padrão estoura o limite |
| D51 | 08/12/2026 | KPIs do Power BI como medidas DAX sobre `vw_aging_carteira`, não colunas da `vw_kpis_carteira` | Uma visão de linha única não responde a filtros; medidas recalculam por UF, fase da obra e empreendimento |
| D52 | 08/12/2026 | Percentuais agregados no Power BI sempre como razão de somas (`DIVIDE(SUM(num), SUM(den))`) | Somar ou tirar média de percentuais de grupos de tamanhos diferentes distorce o resultado |
| D53 | 08/12/2026 | Regra de consistência na gold: excluir informe com créditos > R$ 1 bi e > 20× o saldo dos certificados | Valores absurdos repetidos na fonte (R$ 435 bi em CRIs de até R$ 0,1 bi) distorciam o mercado inteiro; silver preserva o dado, gold aplica a regra e mostra o que excluiu |
| D54 | 08/12/2026 | Visões de CRI só com meses de entrega completa (≥ 50% do maior número de informes) | A CVM publica o mês em andamento com poucos informes; sem o corte, os gráficos mostram queda falsa no último mês |
| D55 | 08/12/2026 | Curva de safra anual exibida só nas idades em que todas as safras mensais do ano foram observadas | Idades parciais mudam a composição do grupo e criam quedas falsas numa métrica acumulada; é a prática padrão de vintage |
| D56 | 08/12/2026 | Previsto da curva de recebimento = parcelas ainda a receber no vencimento (sem antecipadas e sem canceladas antes de vencer) | Incluir parcelas já pagas ou extintas inflava o previsto e fazia parecer inadimplência |
| D57 | 08/12/2026 | Série de CRI com saldo > R$ 500 mi excluída quando > 20× a própria mediana ou com valor por certificado > R$ 50 mi | Saltos de unidade (×1.000) e valores unitários impossíveis distorciam saldo, atraso e spread do mercado; silver preserva a fonte, gold aplica a regra e mostra o que excluiu. Revisa a leitura das subordinadas BRBSCS feita na D31 |
| D58 | 08/12/2026 | Substituir a composição do lastro por inadimplência over 90 por tipo de lastro predominante, com a carteira própria como referência | Transforma um gráfico descritivo em benchmark: a carteira está melhor ou pior que créditos imobiliários securitizados parecidos — argumento direto para custo de captação |
