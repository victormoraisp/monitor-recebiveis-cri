"""Conexão com o banco Postgres do Supabase e registro de cargas (etl_log)."""
import os

from dotenv import load_dotenv
from sqlalchemy import create_engine, text
from sqlalchemy.engine import Engine

load_dotenv()


def get_engine() -> Engine:
    url = os.getenv("SUPABASE_DB_URL")
    if not url:
        raise ValueError("SUPABASE_DB_URL não encontrada no .env")
    # keepalives: evita que roteador/firewall derrube a conexão em consultas longas sem tráfego
    return create_engine(url, pool_pre_ping=True, connect_args={
        "keepalives": 1, "keepalives_idle": 30, "keepalives_interval": 10, "keepalives_count": 5,
    })


def registrar_log(engine: Engine, fonte: str, tabela_destino: str,
                  linhas: int | None, status: str, mensagem: str | None = None) -> None:
    """Grava uma linha em bronze.etl_log para cada execução de carga."""
    with engine.begin() as conn:
        conn.execute(
            text("""
                insert into bronze.etl_log (fonte, tabela_destino, linhas, status, mensagem)
                values (:fonte, :tabela, :linhas, :status, :mensagem)
            """),
            {"fonte": fonte, "tabela": tabela_destino, "linhas": linhas,
             "status": status, "mensagem": mensagem},
        )
