-- =============================================================
-- 01_carteira.sql
-- Camada gold da carteira de pró-soluto.
--   gold.vw_aging_carteira         (view)              aging + PDD por empreendimento
--   gold.vw_kpis_carteira          (view)              indicadores-resumo da data-base
--   gold.mv_inadimplencia_safra    (materialized view) curva de safra: % over 90 por mês de vida
--   gold.mv_curva_recebimento      (materialized view) previsto x recebido x projetado por mês
--   gold.vw_inadimplencia_safra / gold.vw_curva_recebimento: views comuns sobre as materialized views
--     (o conector PostgreSQL do Power BI não lista materialized views; ver D49)
-- As materialized views são recriadas por este script e preenchidas por gold.atualizar().
-- =============================================================

-- Premissas de provisão (PDD) por faixa de atraso (D41) -------------
create table if not exists gold.premissa_pdd (
    faixa_aging  text primary key,
    ordem        integer not null,
    pct_pdd      numeric(5,4) not null
);
insert into gold.premissa_pdd (faixa_aging, ordem, pct_pdd) values
    ('a vencer', 0, 0.0050),
    ('1-30',     1, 0.0100),
    ('31-60',    2, 0.0300),
    ('61-90',    3, 0.1000),
    ('91-180',   4, 0.3000),
    ('181-360',  5, 0.7000),
    ('>360',     6, 1.0000)
on conflict (faixa_aging) do update set ordem = excluded.ordem, pct_pdd = excluded.pct_pdd;
alter table gold.premissa_pdd enable row level security;

-- 1) Aging + PDD -----------------------------------------------------
create or replace view gold.vw_aging_carteira as
select c.empreendimento,
       c.cidade,
       c.uf,
       c.fase_obra,
       f.faixa_aging,
       f.ordem                                        as ordem_faixa,
       count(*)                                       as parcelas,
       count(distinct p.id_contrato)                  as contratos,
       sum(p.valor_corrigido)                         as saldo,
       f.pct_pdd,
       round(sum(p.valor_corrigido) * f.pct_pdd, 2)   as pdd,
       max(p.data_base)                               as data_base
from silver.carteira_parcelas p
join silver.carteira_contratos c using (id_contrato)
join gold.premissa_pdd f on f.faixa_aging = coalesce(p.faixa_aging, 'a vencer')
where p.em_aberto
group by c.empreendimento, c.cidade, c.uf, c.fase_obra, f.faixa_aging, f.ordem, f.pct_pdd;

-- 2) KPIs da data-base -----------------------------------------------
create or replace view gold.vw_kpis_carteira as
with p as (
    select sum(valor_corrigido) filter (where em_aberto)                         as saldo_aberto,
           sum(valor_corrigido) filter (where status = 'vencida')                as saldo_vencido,
           sum(valor_corrigido) filter (where status = 'vencida' and dias_atraso > 90) as saldo_over90,
           max(data_base)                                                        as data_base
    from silver.carteira_parcelas
),
c as (
    select count(*)                                                  as contratos,
           count(*) filter (where status_contrato = 'ativo')         as contratos_ativos,
           count(*) filter (where status_contrato = 'quitado')       as contratos_quitados,
           count(*) filter (where status_contrato = 'distratado')    as contratos_distratados,
           sum(valor_pro_soluto)                                     as pro_soluto_originado
    from silver.carteira_contratos
),
a as (select sum(pdd) as pdd from gold.vw_aging_carteira)
select p.data_base,
       c.contratos, c.contratos_ativos, c.contratos_quitados, c.contratos_distratados,
       round(c.contratos_distratados::numeric / nullif(c.contratos, 0), 4)  as taxa_distrato,
       c.pro_soluto_originado,
       p.saldo_aberto,
       p.saldo_vencido,
       round(p.saldo_vencido / nullif(p.saldo_aberto, 0), 4)               as pct_vencido,
       p.saldo_over90,
       round(p.saldo_over90 / nullif(p.saldo_aberto, 0), 4)                as pct_over90,
       a.pdd,
       round(a.pdd / nullif(p.saldo_aberto, 0), 4)                         as pct_pdd
from p, c, a;

-- 3) Curva de safra (vintage) ----------------------------------------
-- Parcela "over 90" no fim do mês M: venceu há mais de 90 dias e ainda não
-- foi paga nem cancelada (distrato) até M. Base: pró-soluto originado da safra.
--   pct_over90 : estoque em atraso > 90 dias no mês (sobe e desce com curas e distratos)
--   pct_ever90 : acumulado de parcelas que já passaram de 90 dias (curva de safra clássica, só sobe)
drop materialized view if exists gold.mv_inadimplencia_safra cascade;      -- remove também a view vw_inadimplencia_safra
do $$ begin                                   -- versão antiga: vw_inadimplencia_safra era materialized view
    if exists (select 1 from pg_matviews where schemaname = 'gold' and matviewname = 'vw_inadimplencia_safra') then
        execute 'drop materialized view gold.vw_inadimplencia_safra cascade';
    end if;
end $$;
drop view if exists gold.vw_inadimplencia_safra;
create materialized view gold.mv_inadimplencia_safra as
with params as (select max(data_base) as data_base from silver.carteira_contratos),
safras as (
    select safra, sum(valor_pro_soluto) as valor_safra, count(*) as contratos
    from silver.carteira_contratos
    group by safra
),
grade as (     -- todos os meses de vida de cada safra até a data-base
    select s.safra, s.valor_safra, s.contratos,
           (date_trunc('month', m) + interval '1 month - 1 day')::date as fim_mes
    from safras s, params pr,
         generate_series(s.safra, pr.data_base, interval '1 month') m
),
periodos as (  -- intervalo em que cada parcela ficou acima de 90 dias de atraso
    select c.safra, p.valor_corrigido,
           p.data_vencimento + 91                                         as inicio,
           coalesce(p.data_pagamento, c.data_distrato, p.data_base + 1)    as fim
    from silver.carteira_parcelas p
    join silver.carteira_contratos c using (id_contrato)
    where p.status in ('paga_em_atraso', 'vencida', 'cancelada')
),
over90 as (
    select o.safra, g.fim_mes,
           sum(o.valor_corrigido) filter (where g.fim_mes < o.fim) as saldo_over90,
           sum(o.valor_corrigido)                                   as saldo_ever90
    from periodos o
    join grade g on g.safra = o.safra and g.fim_mes >= o.inicio
    where o.fim > o.inicio
    group by o.safra, g.fim_mes
)
select g.safra,
       date_trunc('quarter', g.safra)::date                                   as safra_trimestre,
       extract(year from g.safra)::int                                        as safra_ano,
       (extract(year from age(g.fim_mes, g.safra)) * 12
        + extract(month from age(g.fim_mes, g.safra)))::int                   as meses_de_vida,
       g.fim_mes                                                              as mes_referencia,
       g.contratos,
       g.valor_safra,
       coalesce(o.saldo_over90, 0)                                            as saldo_over90,
       round(coalesce(o.saldo_over90, 0) / nullif(g.valor_safra, 0), 6)       as pct_over90,
       coalesce(o.saldo_ever90, 0)                                            as saldo_ever90,
       round(coalesce(o.saldo_ever90, 0) / nullif(g.valor_safra, 0), 6)       as pct_ever90
from grade g
left join over90 o using (safra, fim_mes)
with no data;

create index if not exists ix_mv_inad_safra on gold.mv_inadimplencia_safra (safra, meses_de_vida);

create view gold.vw_inadimplencia_safra as select * from gold.mv_inadimplencia_safra;

-- 4) Curva de recebimento --------------------------------------------
-- Até a data-base: previsto (vencimentos ainda a receber) x recebido (pagamentos).
-- Depois: projetado = a vencer x taxa histórica de recebimento das parcelas
-- vencidas há mais de 180 dias (já "maduras").
drop materialized view if exists gold.mv_curva_recebimento cascade;      -- remove também a view vw_curva_recebimento
do $$ begin                                   -- versão antiga: vw_curva_recebimento era materialized view
    if exists (select 1 from pg_matviews where schemaname = 'gold' and matviewname = 'vw_curva_recebimento') then
        execute 'drop materialized view gold.vw_curva_recebimento cascade';
    end if;
end $$;
drop view if exists gold.vw_curva_recebimento;
create materialized view gold.mv_curva_recebimento as
with params as (select max(data_base) as data_base from silver.carteira_parcelas),
taxa as (
    select round(sum(p.valor_corrigido) filter (where p.status in ('paga', 'paga_em_atraso', 'antecipada'))
                 / nullif(sum(p.valor_corrigido), 0), 6) as taxa_recebimento
    from silver.carteira_parcelas p, params pr
    where p.data_vencimento <= pr.data_base - 180
),
previsto as (   -- o que ainda estava a receber no vencimento (D56):
                -- sem parcelas antecipadas (dinheiro já entrou antes) e sem
                -- parcelas canceladas por distrato antes de vencer
    select p.mes_vencimento as mes, sum(p.valor_corrigido) as valor_previsto
    from silver.carteira_parcelas p
    join silver.carteira_contratos c using (id_contrato)
    where p.status <> 'antecipada'
      and not (p.status = 'cancelada' and p.data_vencimento > c.data_distrato)
    group by 1
),
recebido as (
    select mes_pagamento as mes,
           sum(valor_pago)                                             as valor_recebido,
           sum(valor_pago) filter (where status = 'paga')              as recebido_em_dia,
           sum(valor_pago) filter (where status = 'paga_em_atraso')    as recebido_em_atraso,
           sum(valor_pago) filter (where status = 'antecipada')        as recebido_antecipado
    from silver.carteira_parcelas
    where data_pagamento is not null
    group by 1
),
a_vencer as (
    select mes_vencimento as mes, sum(valor_corrigido) as valor_a_vencer
    from silver.carteira_parcelas
    where status = 'a_vencer'
    group by 1
),
meses as (
    select mes from previsto union select mes from recebido
)
select m.mes,
       case when m.mes <= date_trunc('month', pr.data_base) then 'realizado' else 'projetado' end as tipo,
       coalesce(p.valor_previsto, 0)                                   as valor_previsto,
       coalesce(r.valor_recebido, 0)                                   as valor_recebido,
       coalesce(r.recebido_em_dia, 0)                                  as recebido_em_dia,
       coalesce(r.recebido_em_atraso, 0)                               as recebido_em_atraso,
       coalesce(r.recebido_antecipado, 0)                              as recebido_antecipado,
       coalesce(a.valor_a_vencer, 0)                                   as valor_a_vencer,
       round(coalesce(a.valor_a_vencer, 0) * t.taxa_recebimento, 2)    as valor_projetado,
       t.taxa_recebimento,
       pr.data_base
from meses m
cross join params pr
cross join taxa t
left join previsto p using (mes)
left join recebido r using (mes)
left join a_vencer a using (mes)
with no data;

create index if not exists ix_mv_curva_mes on gold.mv_curva_recebimento (mes);

create view gold.vw_curva_recebimento as select * from gold.mv_curva_recebimento;
