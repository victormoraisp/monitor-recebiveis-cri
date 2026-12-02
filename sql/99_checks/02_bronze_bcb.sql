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

-- 2) Os 3 valores mais recentes de cada série (lidos do JSON)
select codigo_serie, data, valor
from (
    select r.codigo_serie,
           e ->> 'data'  as data,
           e ->> 'valor' as valor,
           row_number() over (partition by r.codigo_serie
                              order by to_date(e ->> 'data', 'DD/MM/YYYY') desc) as rn
    from bronze.bcb_series_raw r
    cross join lateral jsonb_array_elements(r.payload) e
    where r.id in (select max(id) from bronze.bcb_series_raw group by codigo_serie)
) t
where rn <= 3
order by codigo_serie, rn;

-- Resultado obtido em 01/12/2026 (validação dos códigos):
-- | codigo_serie | data       | valor    |
-- | 11           | 01/12/2026 | 0.050788 |  Selic  ≈ 13,65% a.a. (252 d.u.)
-- | 12           | 30/11/2026 | 0.050788 |  CDI    = Selic  -> em investigação (ver 03_silver_indicadores.sql)
-- | 192          | 01/10/2026 | 0.37     |  INCC-M -> código 192 validado
-- | 433          | 01/10/2026 | 0.14     |  IPCA

-- 3) Log das cargas
select * from bronze.etl_log order by executado_em desc limit 10;
