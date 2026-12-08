-- =============================================================
-- 08_gold.sql
-- Conferência da camada gold.
-- =============================================================

-- 1) KPIs da carteira na data-base
select * from gold.vw_kpis_carteira;

-- 2) Aging e PDD
select faixa_aging, sum(parcelas) as parcelas, round(sum(saldo) / 1e6, 2) as saldo_mi,
       max(pct_pdd) as pct_pdd, round(sum(pdd) / 1e6, 2) as pdd_mi
from gold.vw_aging_carteira
group by faixa_aging, ordem_faixa
order by ordem_faixa;

-- 3) Curva de safra: % que já passou de 90 dias (ever 90) aos 6, 12, 24 e 36 meses de vida
select safra_ano,
       round(100 * sum(saldo_ever90) filter (where meses_de_vida = 6)  / nullif(sum(valor_safra) filter (where meses_de_vida = 6), 0), 2)  as m6,
       round(100 * sum(saldo_ever90) filter (where meses_de_vida = 12) / nullif(sum(valor_safra) filter (where meses_de_vida = 12), 0), 2) as m12,
       round(100 * sum(saldo_ever90) filter (where meses_de_vida = 24) / nullif(sum(valor_safra) filter (where meses_de_vida = 24), 0), 2) as m24,
       round(100 * sum(saldo_ever90) filter (where meses_de_vida = 36) / nullif(sum(valor_safra) filter (where meses_de_vida = 36), 0), 2) as m36
from gold.vw_inadimplencia_safra
group by safra_ano
order by safra_ano;

-- 4) Curva de recebimento: 3 meses realizados + 6 projetados
select mes, tipo, round(valor_previsto / 1e3, 1) as previsto_mil, round(valor_recebido / 1e3, 1) as recebido_mil,
       round(valor_projetado / 1e3, 1) as projetado_mil, taxa_recebimento
from gold.vw_curva_recebimento
where mes between (date_trunc('month', data_base) - interval '2 months') and (date_trunc('month', data_base) + interval '6 months')
order by mes;

-- 5) Referência de custo de captação (CRI sênior)
select * from gold.vw_referencia_captacao;

-- 6) Painel CRI: último mês por classe
select classe, sum(series) as series, round(sum(saldo) / 1e9, 2) as saldo_bi,
       round(100 * sum(saldo_em_atraso) / nullif(sum(saldo), 0), 2) as pct_atraso
from gold.vw_painel_cri
where data_referencia = (select max(data_referencia) from gold.vw_painel_cri)
group by classe
order by saldo_bi desc;

-- 7) Informes excluídos da vw_cri_lastro pela regra de consistência (D53)
select data_referencia, informes, informes_excluidos,
       round(creditos_excluidos / 1e9, 2) as creditos_excluidos_bi,
       round(creditos_total / 1e9, 2)     as creditos_considerados_bi
from gold.vw_cri_lastro
order by data_referencia;

-- 8) Séries excluídas por saldo inconsistente (D57)
select data_referencia, sum(series_excluidas) as series_excluidas,
       round(sum(saldo_excluido) / 1e9, 1) as saldo_excluido_bi,
       round(sum(saldo) / 1e9, 1) as saldo_considerado_bi,
       round(sum(saldo_em_atraso) / 1e9, 1) as atraso_bi
from gold.vw_painel_cri
group by 1
order by 1;

-- 9) Over 90 dos lastros de CRI por tipo (último mês completo) x carteira própria
select l.lastro_predominante, l.informes,
       round(l.carteira_total / 1e9, 1)  as carteira_bi,
       round(100 * l.pct_nao_pagos, 2)   as pct_nao_pagos,
       round(100 * l.pct_over90, 2)      as pct_over90,
       round(100 * k.pct_over90, 2)      as pct_over90_carteira_propria
from gold.vw_cri_inadimplencia_lastro l
cross join gold.vw_kpis_carteira k
where l.data_referencia = (select max(data_referencia) from gold.vw_cri_inadimplencia_lastro)
order by l.carteira_total desc;
