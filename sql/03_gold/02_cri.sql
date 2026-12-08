-- =============================================================
-- 02_cri.sql
-- Camada gold do mercado de CRI e da referência de custo de captação.
--   gold.mv_painel_cri           (materialized view) saldo, atraso e spread por mês, classe e indexador
--   gold.vw_painel_cri           (view)              leitura da materialized view (Power BI, D49)
--   gold.vw_cri_lastro           (view)              natureza do lastro e inadimplência (sem informes inconsistentes, D53)
--   gold.vw_cri_inadimplencia_lastro (view)          % não pagos e over 90 por tipo de lastro predominante
--   gold.vw_referencia_captacao  (view)              custo de captação via CRI sênior x CDI/IPCA atuais
-- =============================================================

-- 0) Meses com entrega completa (D54) ---------------------------------
-- Mês de referência recente pode ter só parte dos informes entregues (ex.: 1 informe).
-- Considera completo o mês com pelo menos 50% do maior número de informes já entregue.
create or replace view gold.vw_cri_meses_completos as
with n as (select data_referencia, count(*) as informes from silver.cri_informe group by 1)
select data_referencia, informes
from n
where informes >= 0.5 * (select max(informes) from n);

-- 0b) Consistência do saldo das séries (D57) -------------------------
-- Série-mês com saldo > R$ 500 mi marcada como inconsistente quando:
--   (a) saldo > 20x a mediana da própria série (ex.: BRIMWLCRICO0, de 0,11 para 109 bi), ou
--   (b) valor por certificado > R$ 50 mi (ex.: séries BRBSCS com R$ 1-4 bi e 4 a 16 certificados).
create or replace view gold.vw_cri_serie_consistencia as
with mediana as (
    select cnpj_emissora, codigo_certificado, classe, numero_serie, codigo_cetip,
           percentile_cont(0.5) within group (order by valor_certificados) as saldo_mediano_serie
    from silver.cri_serie
    group by 1, 2, 3, 4, 5
)
select s.*,
       m.saldo_mediano_serie,
       coalesce(s.valor_certificados > 5e8
                and (s.valor_certificados > 20 * coalesce(m.saldo_mediano_serie, 0)
                     or s.valor_certificados / nullif(s.quantidade_certificados, 0) > 5e7),
                false) as saldo_inconsistente
from silver.cri_serie s
join mediana m using (cnpj_emissora, codigo_certificado, classe, numero_serie, codigo_cetip);

-- 1) Painel de séries ------------------------------------------------
drop materialized view if exists gold.mv_painel_cri cascade;      -- remove também a view vw_painel_cri
do $$ begin                                   -- versão antiga: vw_painel_cri era materialized view
    if exists (select 1 from pg_matviews where schemaname = 'gold' and matviewname = 'vw_painel_cri') then
        execute 'drop materialized view gold.vw_painel_cri cascade';
    end if;
end $$;
drop view if exists gold.vw_painel_cri;
create materialized view gold.mv_painel_cri as
select data_referencia,
       classe,
       indexador,
       count(*) filter (where not saldo_inconsistente)                   as series,
       count(distinct codigo_certificado) filter (where not saldo_inconsistente) as certificados,
       sum(valor_certificados) filter (where not saldo_inconsistente)    as saldo,
       sum(valor_certificados) filter (where em_atraso and not saldo_inconsistente) as saldo_em_atraso,
       round(sum(valor_certificados) filter (where em_atraso and not saldo_inconsistente)
             / nullif(sum(valor_certificados) filter (where not saldo_inconsistente), 0), 6) as pct_saldo_em_atraso,
       count(*) filter (where taxa_valida and not saldo_inconsistente)   as series_taxa_valida,
       percentile_cont(0.5) within group (order by spread_aa)
           filter (where taxa_valida and not saldo_inconsistente)        as spread_mediano,
       percentile_cont(0.25) within group (order by spread_aa)
           filter (where taxa_valida and not saldo_inconsistente)        as spread_p25,
       percentile_cont(0.75) within group (order by spread_aa)
           filter (where taxa_valida and not saldo_inconsistente)        as spread_p75,
       sum(valor_certificados * spread_aa) filter (where taxa_valida and not saldo_inconsistente)
           / nullif(sum(valor_certificados) filter (where taxa_valida and not saldo_inconsistente), 0) as spread_ponderado,
       count(*) filter (where saldo_inconsistente)                       as series_excluidas,
       sum(valor_certificados) filter (where saldo_inconsistente)        as saldo_excluido
from gold.vw_cri_serie_consistencia
where data_referencia in (select data_referencia from gold.vw_cri_meses_completos)
group by data_referencia, classe, indexador
with no data;

create index if not exists ix_mv_painel_cri on gold.mv_painel_cri (data_referencia, classe, indexador);

create view gold.vw_painel_cri as select * from gold.mv_painel_cri;

-- 2) Lastro e inadimplência da carteira dos CRIs ---------------------
-- Regra de qualidade (D53): informe inconsistente quando os créditos declarados
-- passam de R$ 1 bi E de 20x o saldo dos certificados do CRI no mês
-- (ex.: OPEA informou R$ 435 bi em "outros" em vários CRIs de até R$ 0,1 bi).
-- A silver mantém o dado da fonte; a gold exclui e informa a quantidade excluída.
drop view if exists gold.vw_cri_lastro;
create view gold.vw_cri_lastro as
with saldo as (
    select codigo_certificado, data_referencia, sum(valor_certificados) as saldo_series
    from silver.cri_serie
    group by 1, 2
),
base as (
    select i.*,
           coalesce(i.creditos_natureza_economica > 1e9
                    and i.creditos_natureza_economica > 20 * coalesce(s.saldo_series, 0), false) as inconsistente
    from silver.cri_informe i
    left join saldo s using (codigo_certificado, data_referencia)
    where i.data_referencia in (select data_referencia from gold.vw_cri_meses_completos)
)
select data_referencia,
       count(*) filter (where not inconsistente)                              as informes,
       sum(creditos_natureza_economica) filter (where not inconsistente)      as creditos_total,
       sum(creditos_incorporacao_imobiliaria) filter (where not inconsistente) as incorporacao,
       sum(creditos_aquisicao_imoveis) filter (where not inconsistente)       as aquisicao_imoveis,
       sum(creditos_alugueis) filter (where not inconsistente)                as alugueis,
       sum(creditos_loteamento) filter (where not inconsistente)              as loteamento,
       sum(creditos_home_equity) filter (where not inconsistente)             as home_equity,
       sum(creditos_multipropriedade) filter (where not inconsistente)        as multipropriedade,
       sum(creditos_outros) filter (where not inconsistente)                  as outros,
       sum(a_vencer) filter (where not inconsistente)                         as a_vencer,
       sum(nao_pagos) filter (where not inconsistente)                        as nao_pagos,
       round(sum(nao_pagos) filter (where not inconsistente)
             / nullif(sum(a_vencer) filter (where not inconsistente)
                      + sum(nao_pagos) filter (where not inconsistente), 0), 6) as pct_nao_pagos,
       sum(nao_pagos_ate30dias) filter (where not inconsistente)              as nao_pagos_ate30,
       sum(coalesce(nao_pagos_31a60dias, 0) + coalesce(nao_pagos_61a90dias, 0))
           filter (where not inconsistente)                                   as nao_pagos_31a90,
       sum(coalesce(nao_pagos_91a120dias, 0) + coalesce(nao_pagos_121a150dias, 0)
           + coalesce(nao_pagos_151a180dias, 0)) filter (where not inconsistente) as nao_pagos_91a180,
       sum(coalesce(nao_pagos_181a360dias, 0) + coalesce(nao_pagos_acima361dias, 0))
           filter (where not inconsistente)                                   as nao_pagos_acima180,
       sum(pre_pagamentos) filter (where not inconsistente)                   as pre_pagamentos,
       count(*) filter (where inconsistente)                                  as informes_excluidos,
       sum(creditos_natureza_economica) filter (where inconsistente)          as creditos_excluidos
from base
group by data_referencia;

-- 2b) Inadimplência dos lastros por tipo predominante (D58) ----------
-- Cada informe é classificado pela categoria de crédito de maior valor.
-- % over 90 = não pagos há mais de 90 dias / (a vencer + não pagos).
-- Mesmas regras de qualidade da vw_cri_lastro (D53) e só meses completos (D54).
drop view if exists gold.vw_cri_inadimplencia_lastro;
create view gold.vw_cri_inadimplencia_lastro as
with saldo as (
    select codigo_certificado, data_referencia, sum(valor_certificados) as saldo_series
    from silver.cri_serie
    group by 1, 2
),
base as (
    select i.*,
           coalesce(i.creditos_natureza_economica > 1e9
                    and i.creditos_natureza_economica > 20 * coalesce(s.saldo_series, 0), false) as inconsistente,
           greatest(coalesce(i.creditos_incorporacao_imobiliaria, 0), coalesce(i.creditos_aquisicao_imoveis, 0),
                    coalesce(i.creditos_alugueis, 0), coalesce(i.creditos_loteamento, 0),
                    coalesce(i.creditos_home_equity, 0), coalesce(i.creditos_multipropriedade, 0),
                    coalesce(i.creditos_outros, 0)) as maior_categoria
    from silver.cri_informe i
    left join saldo s using (codigo_certificado, data_referencia)
    where i.data_referencia in (select data_referencia from gold.vw_cri_meses_completos)
),
classificado as (
    select *,
           case
               when maior_categoria = 0                                             then 'Sem informação'
               when coalesce(creditos_incorporacao_imobiliaria, 0) = maior_categoria then 'Incorporação'
               when coalesce(creditos_aquisicao_imoveis, 0) = maior_categoria        then 'Aquisição de imóveis'
               when coalesce(creditos_alugueis, 0) = maior_categoria                 then 'Aluguéis'
               when coalesce(creditos_loteamento, 0) = maior_categoria               then 'Loteamento'
               when coalesce(creditos_home_equity, 0) = maior_categoria              then 'Home equity'
               when coalesce(creditos_multipropriedade, 0) = maior_categoria         then 'Multipropriedade'
               else 'Outros'
           end as lastro_predominante,
           coalesce(nao_pagos_91a120dias, 0) + coalesce(nao_pagos_121a150dias, 0)
             + coalesce(nao_pagos_151a180dias, 0) + coalesce(nao_pagos_181a360dias, 0)
             + coalesce(nao_pagos_acima361dias, 0) as nao_pagos_over90
    from base
    where not inconsistente
)
select data_referencia,
       lastro_predominante,
       count(*)                                                       as informes,
       sum(coalesce(a_vencer, 0) + coalesce(nao_pagos, 0))            as carteira_total,
       sum(coalesce(nao_pagos, 0))                                    as nao_pagos,
       sum(nao_pagos_over90)                                          as nao_pagos_over90,
       round(sum(coalesce(nao_pagos, 0))
             / nullif(sum(coalesce(a_vencer, 0) + coalesce(nao_pagos, 0)), 0), 6) as pct_nao_pagos,
       round(sum(nao_pagos_over90)
             / nullif(sum(coalesce(a_vencer, 0) + coalesce(nao_pagos, 0)), 0), 6) as pct_over90
from classificado
group by data_referencia, lastro_predominante;

-- 3) Referência de custo de captação ---------------------------------
-- Último mês da CVM: spread de CRI sênior (taxa válida) por indexador,
-- convertido em custo anual com o CDI atual e o IPCA acumulado em 12 meses.
create or replace view gold.vw_referencia_captacao as
with ultimo as (select max(data_referencia) as ref from gold.vw_cri_meses_completos),
spreads as (
    select s.indexador,
           count(*)                                                                  as series,
           sum(s.valor_certificados)                                                 as saldo,
           percentile_cont(0.25) within group (order by s.spread_aa)                 as spread_p25,
           percentile_cont(0.50) within group (order by s.spread_aa)                 as spread_mediano,
           percentile_cont(0.75) within group (order by s.spread_aa)                 as spread_p75
    from gold.vw_cri_serie_consistencia s, ultimo u
    where s.data_referencia = u.ref
      and s.classe = 'Sênior'
      and s.taxa_valida
      and not s.saldo_inconsistente
      and s.indexador in ('IPCA', 'CDI')
      and coalesce(s.percentual_cdi, 100) = 100
    group by s.indexador
),
cdi as (   -- CDI anualizado (252 d.u.) do último dia disponível
    select data, (power(1 + valor / 100, 252) - 1) * 100 as cdi_aa
    from silver.indicadores
    where codigo_serie = 12
    order by data desc
    limit 1
),
ipca as (  -- IPCA acumulado nos últimos 12 meses publicados
    select max(data) as data, (exp(sum(ln(1 + valor / 100))) - 1) * 100 as ipca_12m
    from (select data, valor from silver.indicadores
          where codigo_serie = 433 order by data desc limit 12) t
)
select u.ref                                                     as referencia_cvm,
       s.indexador,
       s.series,
       s.saldo,
       round(s.spread_p25::numeric, 2)                           as spread_p25,
       round(s.spread_mediano::numeric, 2)                       as spread_mediano,
       round(s.spread_p75::numeric, 2)                           as spread_p75,
       case s.indexador when 'CDI' then cdi.data else ipca.data end   as data_indexador,
       round(case s.indexador when 'CDI' then cdi.cdi_aa else ipca.ipca_12m end::numeric, 2) as indexador_aa,
       round(((1 + case s.indexador when 'CDI' then cdi.cdi_aa else ipca.ipca_12m end / 100)
              * (1 + s.spread_mediano / 100) - 1)::numeric * 100, 2)                      as custo_total_aa_mediano
from spreads s, ultimo u, cdi, ipca;
