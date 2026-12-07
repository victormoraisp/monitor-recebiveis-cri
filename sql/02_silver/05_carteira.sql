-- =============================================================
-- 05_carteira.sql
-- Camada silver da carteira sintética de pró-soluto.
--   silver.carteira_contratos  -> contrato + safra e fase da obra na data-base
--   silver.carteira_parcelas   -> parcela + atraso, faixa de aging e saldo em aberto
--   silver.atualizar_carteira() -> recarga completa a partir da bronze
-- =============================================================

create table if not exists silver.carteira_contratos (
    id_contrato          integer       primary key,
    id_cliente           integer       not null,
    empreendimento       text          not null,
    cidade               text          not null,
    uf                   text          not null,
    data_lancamento      date          not null,
    data_entrega_chaves  date          not null,
    data_venda           date          not null,
    safra                date          not null,          -- mês da venda
    valor_imovel         numeric(14,2) not null,
    valor_pro_soluto     numeric(14,2) not null,
    pct_pro_soluto       numeric(6,4)  not null,          -- pró-soluto / imóvel
    qtd_parcelas         integer       not null,
    renda_familiar       numeric(14,2) not null,
    comprometimento_renda numeric(6,4) not null,          -- 1ª parcela / renda
    status_contrato      text          not null,
    data_quitacao        date,
    data_distrato        date,
    fase_obra            text          not null,          -- obra | pos_chaves (na data-base)
    data_base            date          not null,
    atualizado_em        timestamptz   not null default now()
);
comment on table silver.carteira_contratos is
    'Contratos de pró-soluto (sintéticos) com safra, % pró-soluto, comprometimento de renda e fase da obra. perfil_risco da bronze não é exposto (parâmetro da simulação).';
alter table silver.carteira_contratos enable row level security;

create table if not exists silver.carteira_parcelas (
    id_contrato          integer       not null references silver.carteira_contratos (id_contrato) on delete cascade,
    numero_parcela       integer       not null,
    data_vencimento      date          not null,
    mes_vencimento       date          not null,
    indice_correcao      text          not null,
    valor_original       numeric(14,2) not null,
    fator_correcao       numeric(14,8) not null,
    valor_corrigido      numeric(14,2) not null,
    data_pagamento       date,
    mes_pagamento        date,
    valor_pago           numeric(14,2),
    encargos_atraso      numeric(14,2),                   -- valor_pago - valor_corrigido (multa + juros)
    status               text          not null,
    dias_atraso          integer,                         -- pagas: dias entre vencimento e pagamento; vencidas: até a data-base
    faixa_aging          text,                            -- só para vencidas: 1-30, 31-60, 61-90, 91-180, 181-360, >360
    em_aberto            boolean       not null,          -- vencida ou a vencer na data-base
    data_base            date          not null,
    atualizado_em        timestamptz   not null default now(),
    primary key (id_contrato, numero_parcela)
);
create index if not exists ix_silver_parcelas_status on silver.carteira_parcelas (status);
comment on table silver.carteira_parcelas is
    'Parcelas de pró-soluto (sintéticas) com dias de atraso, faixa de aging e indicador de saldo em aberto na data-base.';
alter table silver.carteira_parcelas enable row level security;

create or replace function silver.atualizar_carteira()
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
    v_contratos integer;
    v_parcelas  integer;
begin
    truncate table silver.carteira_parcelas, silver.carteira_contratos;

    insert into silver.carteira_contratos (
           id_contrato, id_cliente, empreendimento, cidade, uf, data_lancamento, data_entrega_chaves,
           data_venda, safra, valor_imovel, valor_pro_soluto, pct_pro_soluto, qtd_parcelas,
           renda_familiar, comprometimento_renda, status_contrato, data_quitacao, data_distrato,
           fase_obra, data_base)
    select c.id_contrato, c.id_cliente, c.empreendimento, c.cidade, c.uf, c.data_lancamento,
           c.data_entrega_chaves, c.data_venda,
           date_trunc('month', c.data_venda)::date,
           c.valor_imovel, c.valor_pro_soluto,
           round(c.valor_pro_soluto / c.valor_imovel, 4),
           c.qtd_parcelas, c.renda_familiar,
           round((c.valor_pro_soluto / c.qtd_parcelas) / nullif(c.renda_familiar, 0), 4),
           c.status_contrato, c.data_quitacao, c.data_distrato,
           case when c.data_entrega_chaves > c.data_base then 'obra' else 'pos_chaves' end,
           c.data_base
    from bronze.carteira_contratos_raw c;
    get diagnostics v_contratos = row_count;

    insert into silver.carteira_parcelas (
           id_contrato, numero_parcela, data_vencimento, mes_vencimento, indice_correcao,
           valor_original, fator_correcao, valor_corrigido, data_pagamento, mes_pagamento,
           valor_pago, encargos_atraso, status, dias_atraso, faixa_aging, em_aberto, data_base)
    select p.id_contrato, p.numero_parcela, p.data_vencimento,
           date_trunc('month', p.data_vencimento)::date,
           p.indice_correcao, p.valor_original, p.fator_correcao, p.valor_corrigido,
           p.data_pagamento, date_trunc('month', p.data_pagamento)::date,
           p.valor_pago,
           case when p.valor_pago is not null then greatest(p.valor_pago - p.valor_corrigido, 0) end,
           p.status,
           a.dias,
           case when p.status = 'vencida' then
                case when a.dias <= 30  then '1-30'
                     when a.dias <= 60  then '31-60'
                     when a.dias <= 90  then '61-90'
                     when a.dias <= 180 then '91-180'
                     when a.dias <= 360 then '181-360'
                     else '>360' end
           end,
           p.status in ('vencida', 'a_vencer'),
           p.data_base
    from bronze.carteira_parcelas_raw p
    cross join lateral (
        select case
                   when p.status = 'vencida'                   then p.data_base - p.data_vencimento
                   when p.status in ('paga', 'paga_em_atraso') then greatest(p.data_pagamento - p.data_vencimento, 0)
               end as dias
    ) a;
    get diagnostics v_parcelas = row_count;

    return jsonb_build_object('carteira_contratos', v_contratos, 'carteira_parcelas', v_parcelas);
end;
$$;

comment on function silver.atualizar_carteira() is
    'Recarga completa da silver da carteira sintética a partir da bronze.';
