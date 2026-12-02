-- =============================================================
-- 02_bronze_bcb.sql
-- Conferência da carga das séries do Banco Central na bronze.
-- =============================================================

-- 1) Resumo por série (última carga)
select codigo_serie,
       nome_serie,
       count(*)              as requisicoes,
       sum(qtd_registros)    as registros,
       min(data_inicial)     as inicio,
       max(data_final)       as fim,
       max(carregado_em)     as ultima_carga
from bronze.bcb_series_raw
group by codigo_serie, nome_serie
order by codigo_serie;

-- 2) Amostra dos 3 valores mais recentes de cada série (lidos do JSON)
select r.codigo_serie,
       e ->> 'data'  as data,
       e ->> 'valor' as valor
from bronze.bcb_series_raw r
cross join lateral jsonb_array_elements(r.payload) e
where r.id in (select max(id) from bronze.bcb_series_raw group by codigo_serie)
order by r.codigo_serie, to_date(e ->> 'data', 'DD/MM/YYYY') desc
limit 12;

-- 3) Log das cargas
select * from bronze.etl_log order by executado_em desc limit 10;
