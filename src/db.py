"""Conexão com o banco Postgres do Supabase."""
import os

from dotenv import load_dotenv
from sqlalchemy import create_engine
from sqlalchemy.engine import Engine

load_dotenv()


def get_engine() -> Engine:
    url = os.getenv("SUPABASE_DB_URL")
    if not url:
        raise ValueError("SUPABASE_DB_URL não encontrada no .env")
    return create_engine(url, pool_pre_ping=True)
