"""Recarrega a camada silver (bronze -> silver) e a gold, registrando no etl_log.

Execução (na raiz do projeto):
    python -m src.transformacao.atualizar_silver            # tudo
    python -m src.transformacao.atualizar_silver cri        # só CVM
    python -m src.transformacao.atualizar_silver indicadores
    python -m src.transformacao.atualizar_silver carteira
"""
import sys
import time

from sqlalchemy import text

from src.db import get_engine, registrar_log

ETAPAS = {
    "indicadores": [("silver.atualizar_indicadores()", "silver.indicadores")],
    "cri": [("silver.atualizar_cri_informe()", "silver.cri_informe"),   # transações separadas:
            ("silver.atualizar_cri_serie()", "silver.cri_serie")],       # consultas mais curtas
    "carteira": [("silver.atualizar_carteira()", "silver.carteira_contratos + silver.carteira_parcelas")],
    "gold": [("gold.atualizar()", "gold (materialized views)")],
}


def executar(engine, nome: str) -> None:
    for funcao, destino in ETAPAS[nome]:
        executar_funcao(engine, funcao, destino)


def executar_funcao(engine, funcao: str, destino: str) -> None:
    inicio = time.perf_counter()
    try:
        with engine.begin() as conn:
            conn.execute(text("set local statement_timeout = '15min'"))
            resultado = conn.execute(text(f"select {funcao}")).scalar()
        segundos = time.perf_counter() - inicio
        linhas = sum(resultado.values()) if isinstance(resultado, dict) else resultado
        registrar_log(engine, "silver", destino, linhas, "sucesso", f"{funcao} em {segundos:.1f}s: {resultado}")
        print(f"[OK]   {funcao:<38} | {resultado} | {segundos:.1f}s")
    except Exception as erro:
        registrar_log(engine, "silver", destino, None, "erro", f"{funcao}: {str(erro)[:450]}")
        print(f"[ERRO] {funcao:<38} | {erro}")


def main() -> None:
    etapas = sys.argv[1:] or list(ETAPAS)
    engine = get_engine()
    for nome in etapas:
        executar(engine, nome)


if __name__ == "__main__":
    main()
