-- =============================================================
-- 05_perfil_cvm.sql
-- Perfil dos dados da CVM para desenhar a camada silver.
-- =============================================================

-- 1) Chave da tabela classe: (certificado, mês, classe, série) é única?
select count(*)                                                           as linhas,
       count(distinct (codigo_identificacao_certificado, data_referencia,
                       classe, numero_serie))                             as chaves_distintas,
       count(distinct (codigo_identificacao_certificado, data_referencia,
                       classe, numero_serie, codigo_cetip))               as chaves_com_cetip
from bronze.cvm_cri_classe;

-- 2) Padrões do texto de taxa (Taxa_Juros): 30 mais frequentes
select taxa_juros, count(*) as ocorrencias
from bronze.cvm_cri_classe
where ano_arquivo = 2026
group by taxa_juros
order by ocorrencias desc
limit 30;

-- 3) Classes e situação das séries
select classe, situacao, count(*) as ocorrencias
from bronze.cvm_cri_classe
where ano_arquivo = 2026
group by classe, situacao
order by ocorrencias desc;

-- 4) Natureza do lastro (onde está o dinheiro), último mês disponível
select round(sum(nullif(creditos_incorporacao_imobiliaria, '')::numeric) / 1e9, 2) as incorporacao_bi,
       round(sum(nullif(creditos_aquisicao_imoveis, '')::numeric)        / 1e9, 2) as aquisicao_imoveis_bi,
       round(sum(nullif(creditos_alugueis, '')::numeric)                 / 1e9, 2) as alugueis_bi,
       round(sum(nullif(creditos_loteamento, '')::numeric)               / 1e9, 2) as loteamento_bi,
       round(sum(nullif(creditos_multipropriedade, '')::numeric)         / 1e9, 2) as multipropriedade_bi,
       round(sum(nullif(creditos_home_equity, '')::numeric)              / 1e9, 2) as home_equity_bi,
       round(sum(nullif(creditos_outros, '')::numeric)                   / 1e9, 2) as outros_bi
from bronze.cvm_cri_creditos
where data_referencia = (select max(data_referencia) from bronze.cvm_cri_creditos);

-- 5) Duplicidades na classe: linhas inteiramente iguais x mesma chave com valores diferentes
select count(*)                                                            as linhas,
       count(distinct (to_jsonb(c) - 'id' - 'carregado_em'))              as linhas_distintas,
       count(*) - count(distinct (to_jsonb(c) - 'id' - 'carregado_em'))   as duplicatas_exatas
from bronze.cvm_cri_classe c;

-- 6) Exemplos de chave repetida com valores diferentes
with chave as (
    select b.codigo_identificacao_certificado, b.data_referencia, b.classe,
           b.numero_serie, b.codigo_cetip
    from bronze.cvm_cri_classe b
    group by 1, 2, 3, 4, 5
    having count(distinct (to_jsonb(b) - 'id' - 'carregado_em')) > 1
    limit 3
)
select c.codigo_identificacao_certificado, c.data_referencia, c.classe, c.numero_serie,
       c.codigo_cetip, c.codigo_isin, c.data_vencimento, c.situacao,
       c.taxa_juros, c.quantidade_certificados, c.valor_certificados
from bronze.cvm_cri_classe c
join chave k using (codigo_identificacao_certificado, data_referencia, classe, numero_serie, codigo_cetip)
order by 1, 2, 3, 4;
