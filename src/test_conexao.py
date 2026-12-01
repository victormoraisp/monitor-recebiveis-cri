"""Testa a conexão com o Supabase e lista as camadas da arquitetura medalhão."""
import pandas as pd

from db import get_engine

QUERY = """
select schema_name
from information_schema.schemata
where schema_name in ('bronze', 'silver', 'gold')
order by schema_name;
"""

if __name__ == "__main__":
    engine = get_engine()
    print(pd.read_sql(QUERY, engine))
    print("Conexão OK")
