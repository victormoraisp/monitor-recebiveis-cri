-- =============================================================
-- 03_silver_indicadores.sql
-- Qualidade da camada silver dos indicadores.
-- =============================================================

-- 1) Cobertura por indicador
select s.indicador, s.periodicidade, s.unidade,
       count(*)    as registros,
       min(i.data) as primeira_data,
       max(i.data) as ultima_data
from silver.indicadores i
join silver.series_bcb s using (codigo_serie)
group by s.indicador, s.periodicidade, s.unidade
order by s.indicador;

-- 2) Testes de qualidade (todas as colunas devem ser 0)
select
    (select count(*) from (select codigo_serie, data from silver.indicadores
                           group by 1, 2 having count(*) > 1) d)              as duplicados,
    (select count(*) from silver.indicadores where valor is null)             as valores_nulos,
    (select count(*) from silver.indicadores i
       join silver.series_bcb s using (codigo_serie)
      where s.periodicidade = 'mensal' and extract(day from i.data) <> 1)     as mensal_fora_dia_1,
    (select count(*) from silver.indicadores i
       join silver.series_bcb s using (codigo_serie)
      where s.periodicidade = 'diaria' and extract(isodow from i.data) > 5)   as diaria_em_fim_de_semana;

-- 3) Consistência de negócio: CDI x Selic (diferença em p.p. ao ano)
select date_trunc('month', c.data)::date                                          as mes,
       round(avg((power(1 + c.valor / 100, 252) - 1) * 100), 2)                   as cdi_aa,
       round(avg((power(1 + s.valor / 100, 252) - 1) * 100), 2)                   as selic_aa,
       round(avg((power(1 + s.valor / 100, 252) - power(1 + c.valor / 100, 252)) * 100), 3) as diferenca_pp
from silver.indicadores c
join silver.indicadores s on s.data = c.data and s.codigo_serie = 11
where c.codigo_serie = 12
group by 1
order by 1 desc
limit 6;

-- 4) Investigação: diferença CDI x Selic efetiva por ano
--    Resultado em 01/12/2026: 0 dias com diferença em todos os anos (2019-2026).
--    Conclusão: CDI e Selic efetiva andam juntos; a regra dos 0,10 p.p. é contra a Selic META.
select extract(year from c.data)::int                                   as ano,
       count(*)                                                         as dias,
       count(*) filter (where c.valor <> s.valor)                       as dias_com_diferenca,
       round(avg((power(1 + s.valor / 100, 252)
                - power(1 + c.valor / 100, 252)) * 100), 3)             as diferenca_media_pp
from silver.indicadores c
join silver.indicadores s on s.data = c.data and s.codigo_serie = 11
where c.codigo_serie = 12
group by 1
order by 1;

-- 5) Validação correta: CDI (anualizado) x Selic META, por ano
--    Esperado: diferença próxima de -0,10 p.p.
--    Resultado em 01/12/2026: -0,100 p.p. em todos os anos (2019-2026) -> CDI validado.
select extract(year from c.data)::int                                   as ano,
       round(avg((power(1 + c.valor / 100, 252) - 1) * 100), 2)         as cdi_aa,
       round(avg(m.valor), 2)                                           as selic_meta_aa,
       round(avg((power(1 + c.valor / 100, 252) - 1) * 100 - m.valor), 3) as diferenca_pp
from silver.indicadores c
join silver.indicadores m on m.data = c.data and m.codigo_serie = 432
where c.codigo_serie = 12
group by 1
order by 1;
