"""Exporta as tabelas do modelo de dados (Power Pivot) para excel/dados/*.csv.

Modelo estrela usado na planilha excel/carteira_power_pivot.xlsx:
    fParcelas    fato: 1 linha por parcela (silver.carteira_parcelas)
    dContratos   dimensão: contrato, empreendimento, UF, safra, fase da obra
    dCalendario  dimensão: datas de 2021 a 2031
    dFaixa       dimensão: faixa de atraso e % de PDD (gold.premissa_pdd)

CSV no padrão do Excel em português: separador ";", decimal ",", UTF-8 com BOM.

Execução (na raiz do projeto):
    python -m src.excel.exportar_base_powerpivot
"""
from pathlib import Path

import pandas as pd
from sqlalchemy import text

from src.db import get_engine

PASTA = Path("excel/dados")

CONSULTAS = {
    "fParcelas": """
        select id_contrato,
               numero_parcela,
               data_vencimento,
               data_pagamento,
               indice_correcao,
               valor_corrigido,
               valor_pago,
               encargos_atraso,
               status,
               dias_atraso,
               case when em_aberto then coalesce(faixa_aging, 'a vencer') end as faixa_aging,
               case when em_aberto then 1 else 0 end                         as em_aberto
        from silver.carteira_parcelas
        order by id_contrato, numero_parcela
    """,
    "dContratos": """
        select id_contrato, empreendimento, cidade, uf, safra, data_venda, data_entrega_chaves,
               fase_obra, status_contrato, valor_imovel, valor_pro_soluto, qtd_parcelas
        from silver.carteira_contratos
        order by id_contrato
    """,
    "dFaixa": """
        select faixa_aging, ordem, pct_pdd from gold.premissa_pdd order by ordem
    """,
}

MESES = ["jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez"]


def calendario() -> pd.DataFrame:
    datas = pd.date_range("2021-01-01", "2031-12-31", freq="D")
    return pd.DataFrame({
        "Data": datas.date,
        "Ano": datas.year,
        "Trimestre": "T" + datas.quarter.astype(str),
        "MesNumero": datas.month,
        "MesNome": [MESES[m - 1] for m in datas.month],
        "AnoMes": datas.strftime("%Y-%m"),
    })


def salvar(df: pd.DataFrame, nome: str) -> None:
    for col in df.select_dtypes("float").columns:     # inteiros com nulos (ex.: dias_atraso) sem ",0"
        serie = df[col].dropna()
        if len(serie) and (serie == serie.round()).all() and not col.startswith(("valor", "encargos", "pct")):
            df[col] = df[col].astype("Int64")
    caminho = PASTA / f"{nome}.csv"
    df.to_csv(caminho, sep=";", decimal=",", index=False, encoding="utf-8-sig", date_format="%Y-%m-%d")
    print(f"[OK]   {caminho} | {len(df):>7,} linhas | {df.shape[1]} colunas")


def main() -> None:
    PASTA.mkdir(parents=True, exist_ok=True)
    engine = get_engine()
    with engine.connect() as conn:
        for nome, sql in CONSULTAS.items():
            salvar(pd.read_sql(text(sql), conn), nome)
    salvar(calendario(), "dCalendario")


if __name__ == "__main__":
    main()
