"""Reconstrói o projeto inteiro no banco, do zero ou de forma incremental.

Etapas (em ordem):
    sql       aplica os scripts de sql/00_setup, 01_bronze, 02_silver e 03_gold (ordem numérica)
    bcb       ingestão do Banco Central (SGS)            -> bronze
    cvm       ingestão do Informe Mensal de CRI (CVM)    -> bronze
    silver    bronze -> silver (indicadores e CRIs)
    carteira  carteira sintética (usa os índices da silver) -> bronze -> silver
    gold      atualiza as materialized views da gold

Todos os scripts são idempotentes: rodar de novo não duplica dados.

Execução (na raiz do projeto):
    python -m src.pipeline                 # todas as etapas
    python -m src.pipeline sql bcb         # só as etapas informadas
"""
import sys
import time
from pathlib import Path

PASTAS_SQL = ["sql/00_setup", "sql/01_bronze", "sql/02_silver", "sql/03_gold"]


def etapa_sql() -> None:
    from src.transformacao.aplicar_sql import aplicar
    for pasta in PASTAS_SQL:
        for arquivo in sorted(Path(pasta).glob("*.sql")):
            aplicar(arquivo.as_posix())


def etapa_bcb() -> None:
    from src.ingestao import bcb_sgs
    bcb_sgs.main()


def etapa_cvm() -> None:
    from src.ingestao import cvm_cri
    sys.argv = sys.argv[:1]          # anos padrão
    cvm_cri.main()


def etapa_silver() -> None:
    from src.transformacao import atualizar_silver
    engine = atualizar_silver.get_engine()
    for nome in ("indicadores", "cri"):          # a carteira depende da etapa seguinte
        atualizar_silver.executar(engine, nome)


def etapa_carteira() -> None:
    from src.geracao import carteira_sintetica
    from src.transformacao import atualizar_silver
    sys.argv = sys.argv[:1]
    carteira_sintetica.main()                    # bronze (usa índices da silver)
    atualizar_silver.executar(atualizar_silver.get_engine(), "carteira")   # silver


def etapa_gold() -> None:
    from src.transformacao import atualizar_silver
    atualizar_silver.executar(atualizar_silver.get_engine(), "gold")


ETAPAS = {
    "sql": etapa_sql,
    "bcb": etapa_bcb,
    "cvm": etapa_cvm,
    "silver": etapa_silver,
    "carteira": etapa_carteira,
    "gold": etapa_gold,
}


def main() -> None:
    pedidas = sys.argv[1:] or list(ETAPAS)
    invalidas = [e for e in pedidas if e not in ETAPAS]
    if invalidas:
        sys.exit(f"Etapas inválidas: {invalidas}. Use: {', '.join(ETAPAS)}")
    for nome in pedidas:
        print(f"\n=== {nome} ===")
        inicio = time.perf_counter()
        ETAPAS[nome]()
        print(f"--- {nome} concluída em {time.perf_counter() - inicio:.1f}s")


if __name__ == "__main__":
    main()
