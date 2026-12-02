"""Executa um arquivo .sql no Supabase (DDL, funções, migrações).

Alternativa ao SQL Editor para scripts longos: sem limite de tempo do painel.

Execução (na raiz do projeto):
    python -m src.transformacao.aplicar_sql sql/02_silver/03_cri.sql
"""
import sys
from pathlib import Path

from src.db import get_engine


def aplicar(caminho: str) -> None:
    sql = Path(caminho).read_text(encoding="utf-8")
    conn = get_engine().raw_connection()
    try:
        with conn.cursor() as cur:
            cur.execute("set statement_timeout = '15min'")
            cur.execute(sql)            # sem parâmetros: o texto vai ao banco como está
        conn.commit()
        print(f"[OK]   {caminho} aplicado")
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit("Uso: python -m src.transformacao.aplicar_sql <arquivo.sql> [<arquivo.sql> ...]")
    for arquivo in sys.argv[1:]:
        aplicar(arquivo)
