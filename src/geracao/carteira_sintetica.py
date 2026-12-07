"""Gera a carteira sintética de pró-soluto e grava na camada bronze.

Simula uma incorporadora fictícia do segmento econômico: empreendimentos,
contratos vendidos entre 2021 e a data-base, parcelas mensais corrigidas
pelo INCC (antes das chaves) e pelo IPCA (depois), usando os índices reais
de silver.indicadores. O comportamento de pagamento de cada cliente segue
uma cadeia de estados de atraso influenciada pelo perfil de risco e pela
Selic meta do mês.

Execução (na raiz do projeto):
    python -m src.geracao.carteira_sintetica              # grava no Supabase
    python -m src.geracao.carteira_sintetica --so-resumo  # só gera e mostra o resumo
"""
import sys
from datetime import date, timedelta

import numpy as np
import pandas as pd
from sqlalchemy import text

from src.db import get_engine, registrar_log

# ---------------------------------------------------------------------------
# Parâmetros da simulação
# ---------------------------------------------------------------------------
SEMENTE = 42
QTD_CONTRATOS = 5_000
DATA_BASE = date(2026, 10, 31)          # último mês com IPCA e INCC publicados
INICIO_VENDAS = date(2021, 1, 1)
ULTIMA_VENDA = date(2026, 9, 30)        # 1ª parcela vence até a data-base

PERFIS = {            # participação, renda média, atraso, cura, quitação mensal, quitação nas chaves
    "bom":   dict(peso=0.66, renda=5200, p_atraso=0.025, p_cura=0.35, p_quit=0.0025, p_quit_chaves=0.08),
    "medio": dict(peso=0.24, renda=4100, p_atraso=0.080, p_cura=0.18, p_quit=0.0012, p_quit_chaves=0.04),
    "ruim":  dict(peso=0.10, renda=3300, p_atraso=0.300, p_cura=0.06, p_quit=0.0003, p_quit_chaves=0.01),
}
MIN_ATRASO_DISTRATO = 6      # parcelas em atraso para entrar em risco de distrato
P_DISTRATO = 0.06            # ao mês, a partir de MIN_ATRASO_DISTRATO
P_PAGA_COM_POUCO_ATRASO = 0.08   # paga a parcela do mês com 1 a 10 dias de atraso
MULTA = 0.02                 # multa por atraso
JUROS_DIA = 0.01 / 30        # juros de mora: 1% a.m. pro rata

CIDADES = [("Campinas", "SP"), ("Ribeirão Preto", "SP"), ("Sorocaba", "SP"), ("Belo Horizonte", "MG"),
           ("Uberlândia", "MG"), ("Contagem", "MG"), ("Goiânia", "GO"), ("Curitiba", "PR"),
           ("Londrina", "PR"), ("Salvador", "BA"), ("Fortaleza", "CE"), ("Campo Grande", "MS")]
NOMES = ["Jardim das Acácias", "Parque dos Ipês", "Vila Bela Vista", "Recanto das Palmeiras",
         "Solar dos Lírios", "Bosque Verde", "Morada do Sol", "Vista Alegre", "Portal das Flores",
         "Jardim Primavera", "Residencial Aurora", "Parque Horizonte", "Villa Toscana", "Mirante do Vale",
         "Reserva das Águas", "Jardim Europa", "Parque Imperial", "Alto da Serra", "Vale dos Pinheiros",
         "Residencial Ouro Verde"]

TABELA_CONTRATOS = "bronze.carteira_contratos_raw"
TABELA_PARCELAS = "bronze.carteira_parcelas_raw"


# ---------------------------------------------------------------------------
# Utilitários de data
# ---------------------------------------------------------------------------
def mes(d: date) -> date:
    return d.replace(day=1)


def soma_meses(d: date, n: int) -> date:
    ano, m = divmod(d.month - 1 + n, 12)
    ultimo_dia = [31, 29 if (d.year + ano) % 4 == 0 else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m]
    return date(d.year + ano, m + 1, min(d.day, ultimo_dia))


def data_aleatoria(rng, inicio: date, fim: date) -> date:
    return inicio + timedelta(days=int(rng.integers(0, (fim - inicio).days + 1)))


# ---------------------------------------------------------------------------
# Índices reais
# ---------------------------------------------------------------------------
def carregar_indices(engine) -> tuple[dict, dict, dict]:
    """INCC e IPCA mensais (% a.m.) e Selic meta média do mês (% a.a.)."""
    df = pd.read_sql(text("""
        select s.indicador, date_trunc('month', i.data)::date as mes, avg(i.valor) as valor
        from silver.indicadores i
        join silver.series_bcb s using (codigo_serie)
        where s.indicador in ('INCC-M', 'IPCA', 'SELIC_META')
        group by 1, 2
    """), engine)
    series = {k: dict(zip(g["mes"], g["valor"].astype(float))) for k, g in df.groupby("indicador")}
    return series["INCC-M"], series["IPCA"], series["SELIC_META"]


def fator_macro(selic: dict, m: date) -> float:
    """Juros altos aumentam o atraso: Selic 10% = 1,0; 14% ≈ 1,16; 2% ≈ 0,68."""
    valor = selic.get(m) or selic[max(selic)]
    return max(0.5, 1 + 0.04 * (valor - 10))


# ---------------------------------------------------------------------------
# Geração
# ---------------------------------------------------------------------------
def gerar_empreendimentos(rng) -> list[dict]:
    emps = []
    for i, nome in enumerate(NOMES):
        cidade, uf = CIDADES[i % len(CIDADES)]
        lancamento = data_aleatoria(rng, date(2020, 6, 1), date(2025, 12, 31))
        emps.append(dict(empreendimento=f"Residencial {nome}" if not nome.startswith("Residencial") else nome,
                         cidade=cidade, uf=uf, data_lancamento=lancamento,
                         data_entrega_chaves=soma_meses(lancamento, int(rng.integers(24, 31)))))
    return emps


def gerar_contrato(rng, id_contrato: int, emp: dict) -> dict:
    perfil = rng.choice(list(PERFIS), p=[p["peso"] for p in PERFIS.values()])
    inicio = max(emp["data_lancamento"], INICIO_VENDAS)
    fim = min(soma_meses(emp["data_lancamento"], 36), ULTIMA_VENDA)
    valor_imovel = round(float(rng.uniform(190_000, 320_000)), -2)
    qtd = int(rng.choice([36, 48, 60], p=[0.3, 0.4, 0.3]))
    return dict(
        id_contrato=id_contrato,
        id_cliente=100_000 + id_contrato,
        **emp,
        data_venda=data_aleatoria(rng, inicio, fim),
        valor_imovel=valor_imovel,
        valor_pro_soluto=round(valor_imovel * float(rng.uniform(0.06, 0.12)), 2),
        qtd_parcelas=qtd,
        perfil_risco=str(perfil),
        renda_familiar=round(float(rng.lognormal(np.log(PERFIS[perfil]["renda"]), 0.25)), 2),
    )


def valor_com_mora(valor: float, vencimento: date, pagamento: date) -> float:
    dias = (pagamento - vencimento).days
    if dias <= 0:
        return round(valor, 2)
    return round(valor * (1 + MULTA + JUROS_DIA * dias), 2)


def simular_parcelas(rng, c: dict, incc: dict, ipca: dict, selic: dict) -> list[dict]:
    """Percorre as parcelas em ordem de vencimento e aplica a cadeia de atraso."""
    p = PERFIS[c["perfil_risco"]]
    valor_original = round(c["valor_pro_soluto"] / c["qtd_parcelas"], 2)
    mes_chaves = mes(c["data_entrega_chaves"])

    # vencimentos e correção monetária acumulada (índice do mês anterior ao vencimento)
    parcelas, fator, m = [], 1.0, mes(c["data_venda"])
    for n in range(1, c["qtd_parcelas"] + 1):
        venc = soma_meses(c["data_venda"], n)
        while m < mes(venc):
            serie = incc if m < mes_chaves else ipca
            fator *= 1 + serie.get(m, 0.0) / 100          # mês sem índice publicado: sem correção
            m = soma_meses(m, 1)
        parcelas.append(dict(
            id_contrato=c["id_contrato"], numero_parcela=n, data_vencimento=venc,
            indice_correcao="INCC" if venc < c["data_entrega_chaves"] else "IPCA",
            valor_original=valor_original, fator_correcao=round(fator, 8),
            valor_corrigido=round(valor_original * fator, 2),
            data_pagamento=None, valor_pago=None, status="a_vencer"))

    atrasadas: list[dict] = []
    c.update(status_contrato="ativo", data_quitacao=None, data_distrato=None)
    for i, parc in enumerate(parcelas):
        venc = parc["data_vencimento"]
        if venc >= DATA_BASE:          # vence na data-base ou depois: ainda não está em atraso
            break

        # quitação antecipada (só quem está em dia): mês a mês ou no mês das chaves
        if not atrasadas:
            p_quit = p["p_quit_chaves"] if mes(venc) == mes_chaves else p["p_quit"]
            if rng.random() < p_quit:
                data_pag = venc - timedelta(days=int(rng.integers(1, 20)))
                for resto in parcelas[i:]:
                    resto.update(data_pagamento=data_pag, valor_pago=resto["valor_corrigido"],
                                 status="antecipada")
                c.update(status_contrato="quitado", data_quitacao=data_pag)
                return parcelas

        macro = fator_macro(selic, mes(venc))
        if atrasadas:
            data_pag = venc + timedelta(days=int(rng.integers(0, 15)))
            if rng.random() < p["p_cura"] and data_pag <= DATA_BASE:   # regulariza tudo
                for a in atrasadas + [parc]:
                    a.update(data_pagamento=data_pag, status="paga_em_atraso" if data_pag > a["data_vencimento"] else "paga",
                             valor_pago=valor_com_mora(a["valor_corrigido"], a["data_vencimento"], data_pag))
                atrasadas = []
            else:
                atrasadas.append(parc)
        elif rng.random() < min(0.95, p["p_atraso"] * macro):  # começa a atrasar
            atrasadas.append(parc)
        else:                                                   # paga no mês
            if rng.random() < P_PAGA_COM_POUCO_ATRASO:
                data_pag = venc + timedelta(days=int(rng.integers(1, 11)))
            else:
                data_pag = venc - timedelta(days=int(rng.integers(0, 6)))
            if data_pag > DATA_BASE:                            # pagaria depois da data-base:
                atrasadas.append(parc)                          # na posição, está em atraso
                continue
            parc.update(data_pagamento=data_pag,
                        status="paga_em_atraso" if data_pag > venc else "paga",
                        valor_pago=valor_com_mora(parc["valor_corrigido"], venc, data_pag))

        if len(atrasadas) >= MIN_ATRASO_DISTRATO and rng.random() < P_DISTRATO:      # distrato
            c.update(status_contrato="distratado", data_distrato=venc + timedelta(days=int(rng.integers(5, 25))))
            for resto in parcelas:
                if resto["data_pagamento"] is None:
                    resto["status"] = "cancelada"
            return parcelas

    for a in atrasadas:                                          # em aberto na data-base
        a["status"] = "vencida"
    if all(x["status"] in ("paga", "paga_em_atraso", "antecipada") for x in parcelas):
        c.update(status_contrato="quitado",
                 data_quitacao=max(x["data_pagamento"] for x in parcelas))
    return parcelas


def gerar(incc: dict, ipca: dict, selic: dict) -> tuple[pd.DataFrame, pd.DataFrame]:
    rng = np.random.default_rng(SEMENTE)
    emps = gerar_empreendimentos(rng)
    contratos, parcelas = [], []
    for id_contrato in range(1, QTD_CONTRATOS + 1):
        c = gerar_contrato(rng, id_contrato, emps[int(rng.integers(0, len(emps)))])
        parcelas.extend(simular_parcelas(rng, c, incc, ipca, selic))
        contratos.append(c)
    df_c = pd.DataFrame(contratos).assign(data_base=DATA_BASE, semente=SEMENTE)
    df_p = pd.DataFrame(parcelas).assign(data_base=DATA_BASE)
    return df_c, df_p


def resumo(df_c: pd.DataFrame, df_p: pd.DataFrame) -> None:
    print(f"Contratos: {len(df_c):,} | Parcelas: {len(df_p):,} | Data-base: {DATA_BASE}")
    print("\nStatus dos contratos (%):")
    print((df_c["status_contrato"].value_counts(normalize=True) * 100).round(1).to_string())
    print("\nStatus das parcelas (%):")
    print((df_p["status"].value_counts(normalize=True) * 100).round(1).to_string())
    vencidas = df_p.loc[df_p["status"] == "vencida", "valor_corrigido"].sum()
    carteira = df_p.loc[df_p["status"].isin(["vencida", "a_vencer"]), "valor_corrigido"].sum()
    venc = df_p[df_p["status"] == "vencida"].copy()
    venc["dias"] = (pd.Timestamp(DATA_BASE) - pd.to_datetime(venc["data_vencimento"])).dt.days
    faixas = pd.cut(venc["dias"], [0, 30, 60, 90, 180, 360, 10_000],
                    labels=["1-30", "31-60", "61-90", "91-180", "181-360", ">360"])
    print("\nAging do vencido (R$ mi):")
    print((venc.groupby(faixas, observed=False)["valor_corrigido"].sum() / 1e6).round(2).to_string())
    print(f"\nCarteira em aberto: R$ {carteira / 1e6:,.1f} mi | Vencida: R$ {vencidas / 1e6:,.1f} mi "
          f"({100 * vencidas / carteira:.1f}%)")


def gravar(engine, df_c: pd.DataFrame, df_p: pd.DataFrame) -> None:
    with engine.begin() as conn:                      # substitui a geração anterior
        conn.execute(text(f"truncate table {TABELA_PARCELAS}, {TABELA_CONTRATOS}"))
        df_c.to_sql("carteira_contratos_raw", conn, schema="bronze", if_exists="append",
                    index=False, method="multi", chunksize=1000)
        df_p.to_sql("carteira_parcelas_raw", conn, schema="bronze", if_exists="append",
                    index=False, method="multi", chunksize=2000)
    registrar_log(engine, "carteira_sintetica", TABELA_CONTRATOS, len(df_c), "sucesso", f"semente {SEMENTE}")
    registrar_log(engine, "carteira_sintetica", TABELA_PARCELAS, len(df_p), "sucesso", f"semente {SEMENTE}")


def main() -> None:
    engine = get_engine()
    incc, ipca, selic = carregar_indices(engine)
    df_c, df_p = gerar(incc, ipca, selic)
    resumo(df_c, df_p)
    if "--so-resumo" not in sys.argv:
        gravar(engine, df_c, df_p)
        print(f"\n[OK]   gravado em {TABELA_CONTRATOS} e {TABELA_PARCELAS}")


if __name__ == "__main__":
    main()
