-- =============================================================
-- 99_atualizar.sql
-- Atualiza as materialized views da camada gold (executar após a silver).
-- =============================================================

create or replace function gold.atualizar()
returns jsonb
language plpgsql
set search_path = ''
as $$
begin
    refresh materialized view gold.vw_inadimplencia_safra;
    refresh materialized view gold.vw_curva_recebimento;
    refresh materialized view gold.vw_painel_cri;
    return jsonb_build_object(
        'vw_inadimplencia_safra', (select count(*) from gold.vw_inadimplencia_safra),
        'vw_curva_recebimento',   (select count(*) from gold.vw_curva_recebimento),
        'vw_painel_cri',          (select count(*) from gold.vw_painel_cri));
end;
$$;

comment on function gold.atualizar() is
    'Recalcula as materialized views da gold (safra, curva de recebimento, painel CRI).';
