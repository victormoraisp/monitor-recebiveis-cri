"""Testa a conexão com o Supabase e lista as camadas existentes (sem depender do pandas)."""
from sqlalchemy import text

from db import get_engine

QUERY = """
select schema_name
from information_schema.schemata
where schema_name in ('bronze', 'silver', 'gold')
order by schema_name;
"""

if __name__ == "__main__":
    with get_engine().connect() as conn:
        camadas = [linha[0] for linha in conn.execute(text(QUERY))]
        versao = conn.execute(text("select version()")).scalar().split(",")[0]
    print(f"Servidor: {versao}")
    print(f"Camadas: {', '.join(camadas) if camadas else '(nenhuma ainda)'}")
    print("Conexão OK")
