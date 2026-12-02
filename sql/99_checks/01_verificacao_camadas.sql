-- =============================================================
-- 01_verificacao_camadas.sql
-- Confere se as camadas existem e se o RLS está ativo nas tabelas.
-- Executado em: 01/12/2026 (Passo 2)
-- =============================================================

-- 1) Camadas criadas
select schema_name
from information_schema.schemata
where schema_name in ('bronze', 'silver', 'gold')
order by schema_name;

-- Resultado obtido em 01/12/2026:
-- | schema_name |
-- | ----------- |
-- | bronze      |
-- | gold        |
-- | silver      |

-- 2) Tabelas por camada e status do RLS
select n.nspname        as schema,
       c.relname        as tabela,
       c.relrowsecurity as rls_ativo
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname in ('bronze', 'silver', 'gold')
  and c.relkind = 'r'
order by 1, 2;
