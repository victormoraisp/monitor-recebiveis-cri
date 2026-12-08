-- =============================================================
-- 02_cri.sql
-- Camada gold do mercado de CRI e da referência de custo de captação.
--   gold.mv_painel_cri           (materialized view) saldo, atraso e spread por mês, classe e indexador
--   gold.vw_painel_cri           (view)              leitura da materialized view (Power BI, D49)
--   gold.vw_cri_lastro           (view)              natureza do lastro e inadimplência da carteira dos CRIs
--   gold.vw_referencia_captacao  (view)              custo de captação via CRI sênior x CDI/IPCA atuais
-- =============================================================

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
       count(*)                                                          as series,
       count(distinct codigo_certificado)                                as certificados,
       sum(valor_certificados)                                           as saldo,
       sum(valor_certificados) filter (where em_atraso)                  as saldo_em_atraso,
       round(sum(valor_certificados) filter (where em_atraso)
             / nullif(sum(valor_certificados), 0), 6)                    as pct_saldo_em_atraso,
       count(*) filter (where taxa_valida)                               as series_taxa_valida,
       percentile_cont(0.5) within group (order by spread_aa)
           filter (where taxa_valida)                                    as spread_mediano,
       percentile_cont(0.25) within group (order by spread_aa)
           filter (where taxa_valida)                                    as spread_p25,
       percentile_cont(0.75) within group (order by spread_aa)
           filter (where taxa_valida)                                    as spread_p75,
       sum(valor_certificados * spread_aa) filter (where taxa_valida)
           / nullif(sum(valor_certificados) filter (where taxa_valida), 0) as spread_ponderado
from silver.cri_serie
group by data_referencia, classe, indexador
with no data;

create index if not exists ix_mv_painel_cri on gold.mv_painel_cri (data_referencia, classe, indexador);

create view gold.vw_painel_cri as select * from gold.mv_painel_cri;

-- 2) Lastro e inadimplência da carteira dos CRIs ---------------------
create or replace view gold.vw_cri_lastro as
select data_referencia,
       count(*)                                         as informes,
       sum(creditos_natureza_economica)                 as creditos_total,
       sum(creditos_incorporacao_imobiliaria)           as incorporacao,
       sum(creditos_aquisicao_imoveis)                  as aquisicao_imoveis,
       sum(creditos_alugueis)                           as alugueis,
       sum(creditos_loteamento)                         as loteamento,
       sum(creditos_home_equity)                        as home_equity,
       sum(creditos_multipropriedade)                   as multipropriedade,
       sum(creditos_outros)                             as outros,
       sum(a_vencer)                                    as a_vencer,
       sum(nao_pagos)                                   as nao_pagos,
       round(sum(nao_pagos) / nullif(sum(a_vencer) + sum(nao_pagos), 0), 6) as pct_nao_pagos,
       sum(nao_pagos_ate30dias)                         as nao_pagos_ate30,
       sum(nao_pagos_31a60dias) + sum(nao_pagos_61a90dias)                 as nao_pagos_31a90,
       sum(nao_pagos_91a120dias) + sum(nao_pagos_121a150dias)
         + sum(nao_pagos_151a180dias)                                      as nao_pagos_91a180,
       sum(nao_pagos_181a360dias) + sum(nao_pagos_acima361dias)            as nao_pagos_acima180,
       sum(pre_pagamentos)                              as pre_pagamentos
from silver.cri_informe
group by data_referencia;

-- 3) Referência de custo de captação ---------------------------------
-- Último mês da CVM: spread de CRI sênior (taxa válida) por indexador,
-- convertido em custo anual com o CDI atual e o IPCA acumulado em 12 meses.
create or replace view gold.vw_referencia_captacao as
with ultimo as (select max(data_referencia) as ref from silver.cri_serie),
spreads as (
    select s.indexador,
           count(*)                                                                  as series,
           sum(s.valor_certificados)                                                 as saldo,
           percentile_cont(0.25) within group (order by s.spread_aa)                 as spread_p25,
           percentile_cont(0.50) within group (order by s.spread_aa)                 as spread_mediano,
           percentile_cont(0.75) within group (order by s.spread_aa)                 as spread_p75
    from silver.cri_serie s, ultimo u
    where s.data_referencia = u.ref
      and s.classe = 'Sênior'
      and s.taxa_valida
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
