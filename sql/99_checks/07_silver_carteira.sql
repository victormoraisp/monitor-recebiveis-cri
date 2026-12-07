-- =============================================================
-- 07_silver_carteira.sql
-- Qualidade e conferência da silver da carteira sintética.
-- =============================================================

-- 1) Reconciliação bronze x silver (as diferenças devem ser 0)
select (select count(*) from bronze.carteira_contratos_raw) - (select count(*) from silver.carteira_contratos) as dif_contratos,
       (select count(*) from bronze.carteira_parcelas_raw)  - (select count(*) from silver.carteira_parcelas)  as dif_parcelas,
       (select sum(valor_corrigido) from bronze.carteira_parcelas_raw)
     - (select sum(valor_corrigido) from silver.carteira_parcelas)                                           as dif_valor;

-- 2) Regras de consistência (todas devem ser 0)
select
    count(*) filter (where status = 'vencida' and (dias_atraso is null or dias_atraso <= 0))     as vencida_sem_atraso,
    count(*) filter (where status = 'vencida' and faixa_aging is null)                          as vencida_sem_faixa,
    count(*) filter (where status = 'a_vencer' and data_vencimento < data_base)                 as a_vencer_ja_vencida,
    count(*) filter (where status in ('paga','paga_em_atraso','antecipada') and data_pagamento is null) as paga_sem_data,
    count(*) filter (where data_pagamento > data_base)                                          as pagamento_futuro,
    count(*) filter (where encargos_atraso > 0 and status <> 'paga_em_atraso')                  as encargo_sem_atraso
from silver.carteira_parcelas;

-- 3) Aging da carteira em aberto na data-base (R$ mi)
select coalesce(faixa_aging, 'a vencer')                         as faixa,
       count(*)                                                  as parcelas,
       round(sum(valor_corrigido) / 1e6, 2)                      as saldo_mi,
       round(100.0 * sum(valor_corrigido) / sum(sum(valor_corrigido)) over (), 2) as pct
from silver.carteira_parcelas
where em_aberto
group by 1
order by min(coalesce(dias_atraso, -1));
