-- =============================================================
-- 02_cvm_cri.sql
-- Informe Mensal de CRI (CVM) - camada bronze.
-- 3 dos 11 arquivos do zip anual, com recorte de colunas (ver D18 e D19).
-- Todas as colunas como texto, exatamente como no CSV; tipagem na silver.
-- Recarga por ano: o script apaga e regrava o ano carregado (ver D20).
-- =============================================================

create table if not exists bronze.cvm_cri_geral (
    id                                  bigint generated always as identity primary key,
    cnpj_emissora                       text,
    codigo_identificacao_certificado    text,
    data_referencia                     text,
    versao                              text,
    data_entrega                        text,
    numero_emissao                      text,
    nome_emissao                        text,
    quantidade_series                   text,
    data_emissao                        text,
    companhia_emissora                  text,
    agente_fiduciario                   text,
    tipo_lastro                         text,
    detalhamento_lastro                 text,
    sobrecolateralizacao                text,
    tipo_retencao_risco                 text,
    agencia_classificadora              text,
    patrimonio_liquido_emissao          text,
    ano_arquivo                         integer     not null,
    carregado_em                        timestamptz not null default now()
);
create index if not exists ix_cvm_cri_geral_ano on bronze.cvm_cri_geral (ano_arquivo);
comment on table bronze.cvm_cri_geral is 'Informe Mensal de CRI - dados gerais da emissão (arquivo inf_mensal_cri_geral)';
alter table bronze.cvm_cri_geral enable row level security;

create table if not exists bronze.cvm_cri_creditos (
    id                                  bigint generated always as identity primary key,
    cnpj_emissora                       text,
    codigo_identificacao_certificado    text,
    data_referencia                     text,
    versao                              text,
    parcelas_atraso                     text,
    concentracao                        text,
    creditos_natureza_economica         text,
    creditos_incorporacao_imobiliaria   text,
    creditos_alugueis                   text,
    creditos_aquisicao_imoveis          text,
    creditos_loteamento                 text,
    creditos_multipropriedade           text,
    creditos_home_equity                text,
    creditos_outros                     text,
    a_vencer                            text,
    a_vencer_ate30dias                  text,
    a_vencer_31a60dias                  text,
    a_vencer_61a90dias                  text,
    a_vencer_91a120dias                 text,
    a_vencer_121a150dias                text,
    a_vencer_151a180dias                text,
    a_vencer_181a360dias                text,
    a_vencer_acima361dias               text,
    nao_pagos                           text,
    nao_pagos_ate30dias                 text,
    nao_pagos_31a60dias                 text,
    nao_pagos_61a90dias                 text,
    nao_pagos_91a120dias                text,
    nao_pagos_121a150dias               text,
    nao_pagos_151a180dias               text,
    nao_pagos_181a360dias               text,
    nao_pagos_acima361dias              text,
    pre_pagamentos                      text,
    pre_pagamento_lastro                text,
    duration_carteira                   text,
    maior_devedor                       text,
    cinco_maiores_devedores             text,
    ano_arquivo                         integer     not null,
    carregado_em                        timestamptz not null default now()
);
create index if not exists ix_cvm_cri_creditos_ano on bronze.cvm_cri_creditos (ano_arquivo);
comment on table bronze.cvm_cri_creditos is 'Informe Mensal de CRI - carteira de créditos: tipo de lastro, aging a vencer e não pagos, pré-pagamentos';
alter table bronze.cvm_cri_creditos enable row level security;

create table if not exists bronze.cvm_cri_classe (
    id                                  bigint generated always as identity primary key,
    cnpj_emissora                       text,
    codigo_identificacao_certificado    text,
    data_referencia                     text,
    versao                              text,
    classe                              text,
    numero_serie                        text,
    tipo_oferta                         text,
    codigo_cetip                        text,
    codigo_isin                         text,
    data_vencimento                     text,
    situacao                            text,
    total_integralizado                 text,
    taxa_juros                          text,
    pagamento_periodicidade             text,
    quantidade_certificados             text,
    valor_certificados                  text,
    rendimentos                         text,
    amortizacoes                        text,
    rentabilidade                       text,
    classificacao_risco_atual           text,
    ano_arquivo                         integer     not null,
    carregado_em                        timestamptz not null default now()
);
create index if not exists ix_cvm_cri_classe_ano on bronze.cvm_cri_classe (ano_arquivo);
comment on table bronze.cvm_cri_classe is 'Informe Mensal de CRI - séries/classes: taxa, situação, saldo dos certificados';
alter table bronze.cvm_cri_classe enable row level security;
