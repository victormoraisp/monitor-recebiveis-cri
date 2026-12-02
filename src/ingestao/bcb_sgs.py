"""Ingestão das séries do Banco Central (API SGS) para a camada bronze.

Execução (na raiz do projeto):
    python -m src.ingestao.bcb_sgs
"""
import json
from datetime import date, timedelta

import requests
from sqlalchemy import text

from src.db import get_engine, registrar_log

URL = "https://api.bcb.gov.br/dados/serie/bcdata.sgs.{codigo}/dados"
HEADERS = {"User-Agent": "Mozilla/5.0", "Accept": "application/json"}

SERIES = {
    433: "IPCA - variação % mensal",
    12: "CDI - % ao dia",
    11: "Selic efetiva (over) - % ao dia",
    432: "Selic meta (Copom) - % ao ano",
    192: "INCC-M - variação % mensal",
}

DATA_INICIAL = date(2019, 1, 1)   # mesmo início dos Informes de CRI da CVM
JANELA_ANOS = 9                   # a API limita cada consulta a 10 anos
TABELA = "bronze.bcb_series_raw"

INSERT = text("""
    insert into bronze.bcb_series_raw
        (codigo_serie, nome_serie, data_inicial, data_final, qtd_registros, payload)
    values
        (:codigo, :nome, :ini, :fim, :qtd, cast(:payload as jsonb))
""")


def janelas(inicio: date, fim: date, anos: int = JANELA_ANOS):
    """Divide o período em blocos que respeitam o limite da API."""
    atual = inicio
    while atual <= fim:
        try:
            limite = atual.replace(year=atual.year + anos)
        except ValueError:  # 29/02
            limite = atual.replace(year=atual.year + anos, day=28)
        fim_bloco = min(limite - timedelta(days=1), fim)
        yield atual, fim_bloco
        atual = fim_bloco + timedelta(days=1)


def buscar(codigo: int, ini: date, fim: date) -> list[dict]:
    params = {
        "formato": "json",
        "dataInicial": ini.strftime("%d/%m/%Y"),
        "dataFinal": fim.strftime("%d/%m/%Y"),
    }
    resp = requests.get(URL.format(codigo=codigo), params=params, headers=HEADERS, timeout=60)
    resp.raise_for_status()
    return resp.json()


def main() -> None:
    engine = get_engine()
    hoje = date.today()

    for codigo, nome in SERIES.items():
        total = 0
        try:
            for ini, fim in janelas(DATA_INICIAL, hoje):
                dados = buscar(codigo, ini, fim)
                with engine.begin() as conn:
                    conn.execute(INSERT, {
                        "codigo": codigo, "nome": nome, "ini": ini, "fim": fim,
                        "qtd": len(dados), "payload": json.dumps(dados),
                    })
                total += len(dados)
            registrar_log(engine, "bcb_sgs", TABELA, total, "sucesso", f"série {codigo}")
            print(f"[OK]   {codigo:>4} | {nome:<30} | {total:>5} registros")
        except Exception as erro:  # registra e segue para a próxima série
            registrar_log(engine, "bcb_sgs", TABELA, total, "erro", f"série {codigo}: {str(erro)[:450]}")
            print(f"[ERRO] {codigo:>4} | {nome:<30} | {erro}")


if __name__ == "__main__":
    main()
