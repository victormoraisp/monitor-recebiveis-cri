-- =============================================================
-- 01_bcb_series_raw.sql
-- Respostas brutas da API SGS do Banco Central (uma linha por requisição).
-- Tabela append-only: cada execução grava um novo snapshot;
-- a camada silver usa sempre a carga mais recente de cada série.
-- =============================================================

create table if not exists bronze.bcb_series_raw (
    id             bigint generated always as identity primary key,
    codigo_serie   integer     not null,               -- código SGS (ex.: 433 = IPCA)
    nome_serie     text        not null,
    data_inicial   date        not null,               -- filtro usado na requisição
    data_final     date        not null,
    qtd_registros  integer     not null,
    payload        jsonb       not null,               -- JSON exatamente como retornado pela API
    carregado_em   timestamptz not null default now()
);

create index if not exists ix_bcb_series_raw_serie
    on bronze.bcb_series_raw (codigo_serie, carregado_em desc);

comment on table bronze.bcb_series_raw is
    'Respostas brutas da API SGS/BCB. Fonte: https://api.bcb.gov.br/dados/serie/bcdata.sgs.{codigo}/dados';

alter table bronze.bcb_series_raw enable row level security;
