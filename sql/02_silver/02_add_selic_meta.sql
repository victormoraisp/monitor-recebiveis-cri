-- =============================================================
-- 02_add_selic_meta.sql
-- Inclui a Selic meta (SGS 432) no cadastro e ajusta a descrição da Selic 11.
-- Motivo: a regra de mercado "CDI ≈ Selic - 0,10 p.p." se refere à Selic META,
-- não à Selic efetiva (SGS 11). Ver diário de bordo, passo 5.
-- A série 432 é publicada em dias corridos (inclui fins de semana),
-- por isso ganha a periodicidade 'diaria_corrida'.
-- =============================================================

alter table silver.series_bcb drop constraint if exists series_bcb_periodicidade_check;
alter table silver.series_bcb add  constraint series_bcb_periodicidade_check
    check (periodicidade in ('diaria', 'diaria_corrida', 'mensal'));

insert into silver.series_bcb (codigo_serie, indicador, descricao, periodicidade, unidade)
values (432, 'SELIC_META', 'Meta da taxa Selic definida pelo Copom', 'diaria_corrida', '% a.a.')
on conflict (codigo_serie) do nothing;

update silver.series_bcb
   set descricao = 'Taxa Selic efetiva (over) - taxa diária'
 where codigo_serie = 11;

select * from silver.series_bcb order by codigo_serie;
