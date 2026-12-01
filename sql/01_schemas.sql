-- =============================================================
-- 01_schemas.sql
-- Camadas da arquitetura medalhão + log de cargas (ETL)
-- =============================================================

create schema if not exists bronze;
create schema if not exists silver;
create schema if not exists gold;

comment on schema bronze is 'Dados brutos, exatamente como recebidos das fontes';
comment on schema silver is 'Dados tipados, limpos e padronizados';
comment on schema gold   is 'Dados modelados para análise e consumo (Power BI / Excel)';

create table if not exists bronze.etl_log (
    id             bigint generated always as identity primary key,
    fonte          text        not null,          -- ex.: 'bcb_sgs', 'cvm_cri'
    tabela_destino text        not null,
    linhas         integer,
    status         text        not null check (status in ('sucesso', 'erro')),
    mensagem       text,
    executado_em   timestamptz not null default now()
);

-- RLS ativo sem políticas: bloqueia acesso via API pública (anon/authenticated).
-- Python e Power BI conectam com o usuário dono das tabelas.
alter table bronze.etl_log enable row level security;
