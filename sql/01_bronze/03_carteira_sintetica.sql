-- =============================================================
-- 03_carteira_sintetica.sql
-- Carteira sintética de pró-soluto de uma incorporadora fictícia.
-- Gerada por src/geracao/carteira_sintetica.py (semente fixa, reprodutível).
-- Cada geração substitui o conteúdo anterior (ver D33).
-- =============================================================

create table if not exists bronze.carteira_contratos_raw (
    id_contrato           integer      primary key,
    id_cliente            integer      not null,
    empreendimento        text         not null,
    cidade                text         not null,
    uf                    text         not null,
    data_lancamento       date         not null,
    data_entrega_chaves   date         not null,
    data_venda            date         not null,
    valor_imovel          numeric(14,2) not null,
    valor_pro_soluto      numeric(14,2) not null,
    qtd_parcelas          integer      not null,
    perfil_risco          text         not null,      -- bom | medio | ruim (usado só na geração)
    renda_familiar        numeric(14,2) not null,
    status_contrato       text         not null,      -- ativo | quitado | distratado
    data_quitacao         date,
    data_distrato         date,
    data_base             date         not null,      -- posição da carteira
    semente               integer      not null,
    carregado_em          timestamptz  not null default now()
);

create table if not exists bronze.carteira_parcelas_raw (
    id_contrato           integer      not null references bronze.carteira_contratos_raw (id_contrato) on delete cascade,
    numero_parcela        integer      not null,
    data_vencimento       date         not null,
    indice_correcao       text         not null,      -- INCC (antes das chaves) | IPCA (depois)
    valor_original        numeric(14,2) not null,
    fator_correcao        numeric(14,8) not null,
    valor_corrigido       numeric(14,2) not null,
    data_pagamento        date,
    valor_pago            numeric(14,2),              -- inclui multa e juros de mora quando pago em atraso
    status                text         not null,      -- paga | paga_em_atraso | antecipada | vencida | a_vencer | cancelada
    data_base             date         not null,
    carregado_em          timestamptz  not null default now(),
    primary key (id_contrato, numero_parcela)
);

create index if not exists ix_carteira_parcelas_venc on bronze.carteira_parcelas_raw (data_vencimento);

comment on table bronze.carteira_contratos_raw is 'Contratos de pró-soluto sintéticos (incorporadora fictícia).';
comment on table bronze.carteira_parcelas_raw  is 'Parcelas dos contratos sintéticos, corrigidas por INCC/IPCA reais da silver.';

alter table bronze.carteira_contratos_raw enable row level security;
alter table bronze.carteira_parcelas_raw  enable row level security;
