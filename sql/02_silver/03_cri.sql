-- =============================================================
-- 03_cri.sql
-- Camada silver do Informe Mensal de CRI (CVM).
--   silver.to_num / silver.to_dt     -> conversões seguras (texto inválido vira nulo)
--   silver.cri_informe               -> 1 linha por certificado e mês (geral + creditos)
--   silver.cri_serie                 -> 1 linha por série/classe e mês, com taxa decomposta
--   silver.atualizar_cri()           -> recarga completa a partir da bronze
-- Regras de deduplicação: ver D23 e D24 em docs/04_decisoes.md
-- =============================================================

-- Conversões seguras ---------------------------------------------
create or replace function silver.to_num(p text)
returns numeric
language sql immutable
set search_path = ''
as $$
    select case
        when p ~ '^\s*-?\d+(\.\d+)?\s*$' then trim(p)::numeric
        when p ~ '^\s*-?\d+(,\d+)?\s*$'  then replace(trim(p), ',', '.')::numeric
    end
$$;

create or replace function silver.to_dt(p text)
returns date
language sql immutable
set search_path = ''
as $$
    select case when p ~ '^\d{4}-\d{2}-\d{2}$' then p::date end
$$;

-- 1) Informe por certificado e mês -------------------------------
create table if not exists silver.cri_informe (
    cnpj_emissora                      text    not null,
    codigo_certificado                 text    not null,
    data_referencia                    date    not null,
    versao                             integer,
    data_entrega                       date,
    companhia_emissora                 text,
    numero_emissao                     text,
    nome_emissao                       text,
    quantidade_series                  integer,
    data_emissao                       date,
    agente_fiduciario                  text,
    tipo_lastro                        text,
    detalhamento_lastro                text,
    sobrecolateralizacao               text,
    tipo_retencao_risco                text,
    agencia_classificadora             text,
    patrimonio_liquido                 numeric,
    concentracao                       text,
    parcelas_atraso                    numeric,
    creditos_natureza_economica        numeric,
    creditos_incorporacao_imobiliaria  numeric,
    creditos_alugueis                  numeric,
    creditos_aquisicao_imoveis         numeric,
    creditos_loteamento                numeric,
    creditos_multipropriedade          numeric,
    creditos_home_equity               numeric,
    creditos_outros                    numeric,
    a_vencer                           numeric,
    a_vencer_ate30dias                 numeric,
    a_vencer_31a60dias                 numeric,
    a_vencer_61a90dias                 numeric,
    a_vencer_91a120dias                numeric,
    a_vencer_121a150dias               numeric,
    a_vencer_151a180dias               numeric,
    a_vencer_181a360dias               numeric,
    a_vencer_acima361dias              numeric,
    nao_pagos                          numeric,
    nao_pagos_ate30dias                numeric,
    nao_pagos_31a60dias                numeric,
    nao_pagos_61a90dias                numeric,
    nao_pagos_91a120dias               numeric,
    nao_pagos_121a150dias              numeric,
    nao_pagos_151a180dias              numeric,
    nao_pagos_181a360dias              numeric,
    nao_pagos_acima361dias             numeric,
    pre_pagamentos                     numeric,
    pre_pagamento_lastro               numeric,
    duration_carteira                  numeric,
    maior_devedor                      numeric,
    cinco_maiores_devedores            numeric,
    atualizado_em                      timestamptz not null default now(),
    primary key (cnpj_emissora, codigo_certificado, data_referencia)
);
comment on table silver.cri_informe is
    'Informe Mensal de CRI tipado: 1 linha por certificado e mês (versão mais recente). Fonte: bronze.cvm_cri_geral + bronze.cvm_cri_creditos';
alter table silver.cri_informe enable row level security;

-- 2) Séries / classes --------------------------------------------
create table if not exists silver.cri_serie (
    cnpj_emissora            text    not null,
    codigo_certificado       text    not null,
    data_referencia          date    not null,
    classe                   text    not null,
    numero_serie             text    not null,
    codigo_cetip             text    not null,          -- '' quando ausente
    codigo_isin              text,
    tipo_oferta              text,
    data_vencimento          date,
    situacao                 text,
    em_atraso                boolean,
    taxa_juros_texto         text,                      -- texto original
    indexador                text,                      -- IPCA | CDI | IGP-M | INCC | TR | PRE | NAO_INFORMADO | OUTRO
    percentual_cdi           numeric,                   -- só para CDI (ex.: 100)
    spread_aa                numeric,                   -- % a.a. sobre o indexador (ou taxa pré)
    taxa_valida              boolean,                   -- indexador reconhecido e spread entre 0 e 100% a.a. (D31)
    pagamento_periodicidade  text,
    total_integralizado      numeric,
    quantidade_certificados  numeric,
    valor_certificados       numeric,                   -- saldo da série no mês
    rendimentos              numeric,
    amortizacoes             numeric,
    rentabilidade            numeric,
    classificacao_risco      text,
    qtd_linhas_origem        integer not null,          -- > 1 indica duplicidade resolvida
    atualizado_em            timestamptz not null default now(),
    primary key (cnpj_emissora, codigo_certificado, data_referencia, classe, numero_serie, codigo_cetip)
);
comment on table silver.cri_serie is
    'Séries de CRI tipadas, 1 linha por série e mês, taxa decomposta em indexador/percentual do CDI/spread. Fonte: bronze.cvm_cri_classe';
alter table silver.cri_serie enable row level security;

-- 3) Recarga bronze -> silver -------------------------------------
create or replace function silver.atualizar_cri_informe()
returns integer
language plpgsql
set search_path = ''
as $$
declare
    v_linhas integer;
begin
    truncate table silver.cri_informe;
    -- Informe: geral + creditos, versão mais recente de cada certificado/mês
    insert into silver.cri_informe (
           cnpj_emissora, codigo_certificado, data_referencia, versao, data_entrega,
           companhia_emissora, numero_emissao, nome_emissao, quantidade_series, data_emissao,
           agente_fiduciario, tipo_lastro, detalhamento_lastro, sobrecolateralizacao,
           tipo_retencao_risco, agencia_classificadora, patrimonio_liquido, concentracao,
           parcelas_atraso,
           creditos_natureza_economica,
           creditos_incorporacao_imobiliaria,
           creditos_alugueis,
           creditos_aquisicao_imoveis,
           creditos_loteamento,
           creditos_multipropriedade,
           creditos_home_equity,
           creditos_outros,
           a_vencer,
           a_vencer_ate30dias,
           a_vencer_31a60dias,
           a_vencer_61a90dias,
           a_vencer_91a120dias,
           a_vencer_121a150dias,
           a_vencer_151a180dias,
           a_vencer_181a360dias,
           a_vencer_acima361dias,
           nao_pagos,
           nao_pagos_ate30dias,
           nao_pagos_31a60dias,
           nao_pagos_61a90dias,
           nao_pagos_91a120dias,
           nao_pagos_121a150dias,
           nao_pagos_151a180dias,
           nao_pagos_181a360dias,
           nao_pagos_acima361dias,
           pre_pagamentos,
           pre_pagamento_lastro,
           duration_carteira,
           maior_devedor,
           cinco_maiores_devedores)
    select distinct on (g.cnpj_emissora, g.codigo_identificacao_certificado, silver.to_dt(g.data_referencia))
           g.cnpj_emissora,
           g.codigo_identificacao_certificado,
           silver.to_dt(g.data_referencia),
           silver.to_num(g.versao)::integer,
           silver.to_dt(g.data_entrega),
           g.companhia_emissora, g.numero_emissao, g.nome_emissao,
           silver.to_num(g.quantidade_series)::integer,
           silver.to_dt(g.data_emissao),
           g.agente_fiduciario, g.tipo_lastro, g.detalhamento_lastro, g.sobrecolateralizacao,
           g.tipo_retencao_risco, g.agencia_classificadora,
           silver.to_num(g.patrimonio_liquido_emissao),
           c.concentracao,
           silver.to_num(c.parcelas_atraso),
           silver.to_num(c.creditos_natureza_economica),
           silver.to_num(c.creditos_incorporacao_imobiliaria),
           silver.to_num(c.creditos_alugueis),
           silver.to_num(c.creditos_aquisicao_imoveis),
           silver.to_num(c.creditos_loteamento),
           silver.to_num(c.creditos_multipropriedade),
           silver.to_num(c.creditos_home_equity),
           silver.to_num(c.creditos_outros),
           silver.to_num(c.a_vencer),
           silver.to_num(c.a_vencer_ate30dias),
           silver.to_num(c.a_vencer_31a60dias),
           silver.to_num(c.a_vencer_61a90dias),
           silver.to_num(c.a_vencer_91a120dias),
           silver.to_num(c.a_vencer_121a150dias),
           silver.to_num(c.a_vencer_151a180dias),
           silver.to_num(c.a_vencer_181a360dias),
           silver.to_num(c.a_vencer_acima361dias),
           silver.to_num(c.nao_pagos),
           silver.to_num(c.nao_pagos_ate30dias),
           silver.to_num(c.nao_pagos_31a60dias),
           silver.to_num(c.nao_pagos_61a90dias),
           silver.to_num(c.nao_pagos_91a120dias),
           silver.to_num(c.nao_pagos_121a150dias),
           silver.to_num(c.nao_pagos_151a180dias),
           silver.to_num(c.nao_pagos_181a360dias),
           silver.to_num(c.nao_pagos_acima361dias),
           silver.to_num(c.pre_pagamentos),
           silver.to_num(c.pre_pagamento_lastro),
           silver.to_num(c.duration_carteira),
           silver.to_num(c.maior_devedor),
           silver.to_num(c.cinco_maiores_devedores)
    from bronze.cvm_cri_geral g
    left join bronze.cvm_cri_creditos c
           on  c.cnpj_emissora                    = g.cnpj_emissora
           and c.codigo_identificacao_certificado = g.codigo_identificacao_certificado
           and c.data_referencia                  = g.data_referencia
           and c.versao                           = g.versao
    where silver.to_dt(g.data_referencia) is not null
    order by g.cnpj_emissora, g.codigo_identificacao_certificado, silver.to_dt(g.data_referencia),
             silver.to_num(g.versao) desc nulls last, g.id desc;
    get diagnostics v_linhas = row_count;
    return v_linhas;
end;
$$;

create or replace function silver.atualizar_cri_serie()
returns integer
language plpgsql
set search_path = ''
as $$
declare
    v_linhas integer;
begin
    truncate table silver.cri_serie;
    -- Séries: versão mais recente; entre linhas repetidas, prefere saldo > 0,
    -- ISIN preenchido e maior saldo
    insert into silver.cri_serie (
           cnpj_emissora, codigo_certificado, data_referencia, classe, numero_serie, codigo_cetip,
           codigo_isin, tipo_oferta, data_vencimento, situacao, em_atraso,
           taxa_juros_texto, indexador, percentual_cdi, spread_aa, taxa_valida, pagamento_periodicidade,
           total_integralizado, quantidade_certificados, valor_certificados, rendimentos,
           amortizacoes, rentabilidade, classificacao_risco, qtd_linhas_origem)
    with base as (
        select b.*,
               silver.to_dt(b.data_referencia)                       as dt_ref,
               coalesce(b.codigo_cetip, '')                          as cetip,
               silver.to_num(b.valor_certificados)                   as valor,
               upper(coalesce(b.taxa_juros, ''))                     as t,
               max(silver.to_num(b.versao)) over (
                   partition by b.cnpj_emissora, b.codigo_identificacao_certificado, b.data_referencia
               )                                                     as versao_max
        from bronze.cvm_cri_classe b
    ),
    ultima_versao as (
        select *,
               count(*) over (partition by cnpj_emissora, codigo_identificacao_certificado, dt_ref,
                                           classe, numero_serie, cetip) as qtd
        from base
        where silver.to_num(versao) is not distinct from versao_max
          and dt_ref is not null
    ),
    taxa as (
        select *,
               case
                   when t ~ 'IPCA'                               then 'IPCA'
                   when t ~ 'IGP-?M'                             then 'IGP-M'
                   when t ~ 'INCC'                               then 'INCC'
                   when t ~ '(^|[^A-Z])(CDI|DI)([^A-Z]|$)'       then 'CDI'
                   when t ~ '(^|[^A-Z])TR([^A-Z]|$)'             then 'TR'
                   when t ~ 'PR[ÉE][- ]?FIXAD'                   then 'PRE'
                   when t ~ 'N[ÃA]O DEFINIDO'
                     or t ~ '^\s*\d+([.,]\d+)?\s*$'              then 'NAO_INFORMADO'   -- só o número, sem indexador
                   when t ~ '\d' and t ~ '%'                     then 'PRE'
                   else 'OUTRO'
               end as idx,
               t ~ '^\s*\d+([.,]\d+)?\s*$' as so_numero,
               -- percentual do CDI (ex.: "100% CDI", "100% DO DI")
               substring(t from '(\d+(?:[.,]\d+)?)\s*%\s*\+?\s*(?:DO\s+|DA\s+)?(?:TAXA\s+)?(?:CDI|DI)(?:[^A-Z]|$)') as pct_cdi_txt,
               -- texto sem o "percentual do indexador" (ex.: "100% IPCA", "100% do DI")
               regexp_replace(t, '\d+(?:[.,]\d+)?\s*%\s*\+?\s*(?:DO\s+|DA\s+)?(?:TAXA\s+)?(?:CDI|DI|IPCA|IGP-?M|INCC|TR)(?:[^A-Z]|$)', ' ', 'g') as t_sem_pct
        from ultima_versao
    ),
    spread as (
        select *,
               silver.to_num(replace(coalesce(
                   substring(t_sem_pct from '(\d+(?:[.,]\d+)?)\s*%'),       -- 1) número seguido de %
                   substring(t_sem_pct from '(\d+(?:[.,]\d+)?)\s*A\.?\s?A'), -- 1b) número seguido de "a.a" sem %
                   substring(t_sem_pct from '\+\s*(\d+(?:[.,]\d+)?)'),     -- 2) número depois de "+"
                   case when so_numero then trim(t) end                      -- 3) texto é só o número
               ), ',', '.')) as spread_bruto
        from taxa
    ),
    calc as (
        select *,
               -- CDI escrito como "106% a.a. + CDI" ou "DI + 150%": número >= 100 é o percentual do CDI
               (idx = 'CDI' and pct_cdi_txt is null and spread_bruto >= 100) as cdi_invertido,
               case
                   when so_numero and spread_bruto < 1   then spread_bruto * 100   -- "0.0892" = 8,92%
                   when idx = 'CDI' and pct_cdi_txt is null and spread_bruto >= 100 then 0
                   when spread_bruto is not null         then spread_bruto
                   when idx in ('IPCA', 'CDI', 'IGP-M', 'INCC', 'TR')
                        and t_sem_pct !~ '\d'            then 0                    -- "IPCA", "DI", "120% do CDI"
               end as spread_final
        from spread
    )
    select distinct on (cnpj_emissora, codigo_identificacao_certificado, dt_ref, classe, numero_serie, cetip)
           cnpj_emissora, codigo_identificacao_certificado, dt_ref, classe, numero_serie, cetip,
           nullif(codigo_isin, ''), tipo_oferta, silver.to_dt(data_vencimento), situacao,
           situacao ilike '%atraso%',
           taxa_juros, idx,
           case when idx = 'CDI' then
                case when cdi_invertido then spread_bruto
                     else coalesce(silver.to_num(replace(pct_cdi_txt, ',', '.')), 100) end
           end,
           spread_final,
           coalesce(idx <> 'OUTRO' and spread_final between 0 and 100, false),   -- D31
           pagamento_periodicidade,
           silver.to_num(total_integralizado),
           silver.to_num(quantidade_certificados),
           valor,
           silver.to_num(rendimentos),
           silver.to_num(amortizacoes),
           silver.to_num(rentabilidade),
           classificacao_risco_atual,
           qtd
    from calc
    order by cnpj_emissora, codigo_identificacao_certificado, dt_ref, classe, numero_serie, cetip,
             (coalesce(valor, 0) > 0) desc,
             (coalesce(codigo_isin, '') !~ '^0*$') desc,
             valor desc nulls last,
             id desc;
    get diagnostics v_linhas = row_count;
    return v_linhas;
end;
$$;

-- Recarga completa (chama as duas etapas em sequência, na mesma transação)
create or replace function silver.atualizar_cri()
returns jsonb
language plpgsql
set search_path = ''
as $$
begin
    return jsonb_build_object('cri_informe', silver.atualizar_cri_informe(),
                              'cri_serie',   silver.atualizar_cri_serie());
end;
$$;

comment on function silver.atualizar_cri() is
    'Recarga completa de silver.cri_informe e silver.cri_serie a partir da bronze da CVM.';
