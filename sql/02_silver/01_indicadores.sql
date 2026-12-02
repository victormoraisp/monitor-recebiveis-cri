-- =============================================================
-- 01_indicadores.sql
-- Camada silver dos indicadores do Banco Central.
--   1. silver.series_bcb      -> cadastro das séries (referência)
--   2. silver.indicadores     -> uma linha por série e data, tipada e sem duplicidade
--   3. silver.atualizar_indicadores() -> transforma bronze em silver (upsert)
-- =============================================================

-- 1) Cadastro das séries ----------------------------------------
create table if not exists silver.series_bcb (
    codigo_serie  integer primary key,
    indicador     text not null unique,                       -- IPCA, CDI, SELIC, INCC-M
    descricao     text not null,
    periodicidade text not null check (periodicidade in ('diaria', 'diaria_corrida', 'mensal')),  -- diaria = dias úteis
    unidade       text not null                               -- % a.d. | % a.m.
);

insert into silver.series_bcb (codigo_serie, indicador, descricao, periodicidade, unidade) values
    (433, 'IPCA',   'Índice Nacional de Preços ao Consumidor Amplo - variação mensal', 'mensal', '% a.m.'),
    (12,  'CDI',    'Taxa DI (CDI) - taxa diária',                                     'diaria', '% a.d.'),
    (11,  'SELIC',      'Taxa Selic efetiva (over) - taxa diária',                     'diaria', '% a.d.'),
    (432, 'SELIC_META', 'Meta da taxa Selic definida pelo Copom',                      'diaria_corrida', '% a.a.'),
    (192, 'INCC-M', 'Índice Nacional de Custo da Construção - variação mensal',        'mensal', '% a.m.')
on conflict (codigo_serie) do nothing;

alter table silver.series_bcb enable row level security;

-- 2) Indicadores tipados ----------------------------------------
create table if not exists silver.indicadores (
    codigo_serie    integer       not null references silver.series_bcb (codigo_serie),
    data            date          not null,
    valor           numeric(14,6) not null,
    id_carga_bronze bigint        not null,                   -- rastreabilidade até a bronze
    atualizado_em   timestamptz   not null default now(),
    primary key (codigo_serie, data)
);

comment on table silver.indicadores is
    'Indicadores do BCB tipados e deduplicados. Valor sempre do snapshot mais recente da bronze.';

alter table silver.indicadores enable row level security;

-- 3) Transformação bronze -> silver -----------------------------
create or replace function silver.atualizar_indicadores()
returns integer
language plpgsql
set search_path = ''
as $$
declare
    v_linhas integer;
begin
    insert into silver.indicadores (codigo_serie, data, valor, id_carga_bronze)
    select distinct on (r.codigo_serie, to_date(e ->> 'data', 'DD/MM/YYYY'))
           r.codigo_serie,
           to_date(e ->> 'data', 'DD/MM/YYYY')        as data,
           nullif(e ->> 'valor', '')::numeric          as valor,
           r.id                                        as id_carga_bronze
    from bronze.bcb_series_raw r
    cross join lateral jsonb_array_elements(r.payload) e
    join silver.series_bcb s on s.codigo_serie = r.codigo_serie
    where nullif(e ->> 'valor', '') is not null
    order by r.codigo_serie, to_date(e ->> 'data', 'DD/MM/YYYY'), r.id desc   -- carga mais recente vence
    on conflict (codigo_serie, data) do update
        set valor           = excluded.valor,
            id_carga_bronze = excluded.id_carga_bronze,
            atualizado_em   = now();

    get diagnostics v_linhas = row_count;
    return v_linhas;
end;
$$;

comment on function silver.atualizar_indicadores() is
    'Upsert de bronze.bcb_series_raw em silver.indicadores. Retorna linhas inseridas/atualizadas.';
