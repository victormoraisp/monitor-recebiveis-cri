-- =============================================================
-- 04_cri_taxa_valida.sql
-- Migração: coluna taxa_valida em silver.cri_serie (D30).
-- Aplicar ANTES de reaplicar 03_cri.sql em bancos já existentes.
-- =============================================================

alter table silver.cri_serie add column if not exists taxa_valida boolean;

comment on column silver.cri_serie.taxa_valida is
    'Indexador reconhecido e spread entre 0 e 30% a.a. Análises de taxa usam apenas taxa_valida = true.';
