-- =============================================================
-- 04_bronze_cvm.sql
-- Conferência da carga do Informe Mensal de CRI na bronze.
-- =============================================================

-- 1) Linhas por tabela e ano
select 'geral' as arquivo, ano_arquivo, count(*) as linhas,
       count(distinct codigo_identificacao_certificado) as certificados,
       min(data_referencia) as primeira_ref, max(data_referencia) as ultima_ref
from bronze.cvm_cri_geral group by ano_arquivo
union all
select 'creditos', ano_arquivo, count(*), count(distinct codigo_identificacao_certificado),
       min(data_referencia), max(data_referencia)
from bronze.cvm_cri_creditos group by ano_arquivo
union all
select 'classe', ano_arquivo, count(*), count(distinct codigo_identificacao_certificado),
       min(data_referencia), max(data_referencia)
from bronze.cvm_cri_classe group by ano_arquivo
order by arquivo, ano_arquivo;

-- 2) Reenvios: certificados com mais de uma versão no mesmo mês
select ano_arquivo,
       count(*) filter (where qtd_versoes > 1) as cert_mes_com_reenvio,
       max(qtd_versoes)                        as max_versoes
from (select ano_arquivo, codigo_identificacao_certificado, data_referencia,
             count(distinct versao) as qtd_versoes
      from bronze.cvm_cri_geral
      group by 1, 2, 3) t
group by ano_arquivo
order by ano_arquivo;

-- 3) Espaço ocupado pelas tabelas bronze (limite do plano gratuito: 500 MB)
select relname as tabela,
       pg_size_pretty(pg_total_relation_size(c.oid)) as tamanho
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'bronze' and c.relkind = 'r'
order by pg_total_relation_size(c.oid) desc;
