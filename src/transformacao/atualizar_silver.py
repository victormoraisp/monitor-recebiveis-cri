"""Recarrega a camada silver (bronze -> silver) e registra no etl_log.

Execução (na raiz do projeto):
    python -m src.transformacao.atualizar_silver            # tudo
    python -m src.transformacao.atualizar_silver cri        # só CVM
    python -m src.transformacao.atualizar_silver indicadores
"""
import sys
import time

from sqlalchemy import text

from src.db import get_engine, registrar_log

ETAPAS = {
    "indicadores": ("silver.atualizar_indicadores()", "silver.indicadores"),
    "cri": ("silver.atualizar_cri()", "silver.cri_informe + silver.cri_serie"),
}


def executar(engine, nome: str) -> None:
    funcao, destino = ETAPAS[nome]
    inicio = time.perf_counter()
    try:
        with engine.begin() as conn:
            conn.execute(text("set local statement_timeout = '15min'"))
            resultado = conn.execute(text(f"select {funcao}")).scalar()
        segundos = time.perf_counter() - inicio
        linhas = sum(resultado.values()) if isinstance(resultado, dict) else resultado
        registrar_log(engine, "silver", destino, linhas, "sucesso", f"{funcao} em {segundos:.1f}s: {resultado}")
        print(f"[OK]   {funcao:<34} | {resultado} | {segundos:.1f}s")
    except Exception as erro:
        registrar_log(engine, "silver", destino, None, "erro", f"{funcao}: {str(erro)[:450]}")
        print(f"[ERRO] {funcao:<34} | {erro}")


def main() -> None:
    etapas = sys.argv[1:] or list(ETAPAS)
    engine = get_engine()
    for nome in etapas:
        executar(engine, nome)


if __name__ == "__main__":
    main()
