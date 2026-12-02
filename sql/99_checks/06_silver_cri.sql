-- =============================================================
-- 06_silver_cri.sql
-- Qualidade da silver da CVM.
-- =============================================================

-- 1) Volume e duplicidades resolvidas
select (select count(*) from silver.cri_informe)                              as informes,
       (select count(*) from silver.cri_serie)                                as series,
       (select count(*) from silver.cri_serie where qtd_linhas_origem > 1)    as series_com_duplicidade,
       (select sum(qtd_linhas_origem - 1) from silver.cri_serie)              as linhas_descartadas;

-- 2) Conversões que falharam (texto preenchido na bronze, nulo na silver)
select
    (select count(*) from bronze.cvm_cri_classe b
      where nullif(b.valor_certificados, '') is not null
        and silver.to_num(b.valor_certificados) is null)                      as valor_certificados_invalido,
    (select count(*) from bronze.cvm_cri_classe b
      where nullif(b.data_vencimento, '') is not null
        and silver.to_dt(b.data_vencimento) is null)                          as data_vencimento_invalida,
    (select count(*) from bronze.cvm_cri_creditos b
      where nullif(b.nao_pagos, '') is not null
        and silver.to_num(b.nao_pagos) is null)                               as nao_pagos_invalido;

-- 3) Decomposição da taxa: cobertura por indexador (último mês)
select indexador,
       count(*)                                                     as series,
       count(spread_aa)                                             as com_spread,
       round(100.0 * count(spread_aa) / count(*), 1)                as pct_com_spread,
       round(avg(spread_aa) filter (where spread_aa between 0 and 40), 2) as spread_medio,
       round(sum(valor_certificados) / 1e9, 2)                      as saldo_bi
from silver.cri_serie
where data_referencia = (select max(data_referencia) from silver.cri_serie)
group by indexador
order by saldo_bi desc nulls last;

-- 4) Taxas não classificadas ou sem spread (amostra)
select taxa_juros_texto, indexador, percentual_cdi, spread_aa, count(*) as ocorrencias
from silver.cri_serie
where indexador = 'OUTRO' or spread_aa is null or spread_aa > 40
group by 1, 2, 3, 4
order by ocorrencias desc
limit 20;

-- 5) Cobertura da taxa válida (último mês): % das séries e do saldo
select count(*)                                                            as series,
       count(*) filter (where taxa_valida)                                 as series_taxa_valida,
       round(100.0 * count(*) filter (where taxa_valida) / count(*), 1)    as pct_series,
       round(100.0 * sum(valor_certificados) filter (where taxa_valida)
                   / sum(valor_certificados), 1)                           as pct_saldo
from silver.cri_serie
where data_referencia = (select max(data_referencia) from silver.cri_serie);

-- 6) Séries com taxa inválida, por saldo (último mês)
select codigo_certificado, classe, numero_serie, taxa_juros_texto, indexador,
       percentual_cdi, spread_aa,
       round(valor_certificados / 1e6, 1)                                  as saldo_mi,
       round(100.0 * valor_certificados / sum(valor_certificados) over (), 2) as pct_saldo_total
from silver.cri_serie
where data_referencia = (select max(data_referencia) from silver.cri_serie)
order by (not taxa_valida) desc, valor_certificados desc nulls last
limit 15;

-- 7) Cobertura e spread por classe (último mês)
select classe,
       count(*)                                                            as series,
       round(100.0 * count(*) filter (where taxa_valida) / count(*), 1)    as pct_series_validas,
       round(100.0 * sum(valor_certificados) filter (where taxa_valida)
                   / nullif(sum(valor_certificados), 0), 1)                as pct_saldo_valido,
       round(percentile_cont(0.5) within group (order by spread_aa)
             filter (where taxa_valida and indexador = 'IPCA')::numeric, 2) as mediana_spread_ipca,
       round(percentile_cont(0.5) within group (order by spread_aa)
             filter (where taxa_valida and indexador = 'CDI')::numeric, 2)  as mediana_spread_cdi,
       round(sum(valor_certificados) / 1e9, 2)                             as saldo_bi
from silver.cri_serie
where data_referencia = (select max(data_referencia) from silver.cri_serie)
group by classe
order by saldo_bi desc;
