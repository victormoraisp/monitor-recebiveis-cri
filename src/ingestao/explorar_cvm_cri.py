"""Exploração inicial do Informe Mensal de CRI (CVM).

Baixa o zip de um ano, lista os arquivos CSV que vêm dentro dele e mostra,
para cada um, a quantidade de linhas, as colunas e uma linha de exemplo.
Serve para desenhar a tabela bronze antes da ingestão definitiva.

Execução (na raiz do projeto):
    python -m src.ingestao.explorar_cvm_cri 2025
"""
import io
import sys
import zipfile
from pathlib import Path

import pandas as pd
import requests

URL = "https://dados.cvm.gov.br/dados/SECURIT/DOC/INF_MENSAL_CRI/DADOS/inf_mensal_cri_{ano}.zip"
PASTA = Path("data/cvm")


def baixar(ano: int) -> Path:
    PASTA.mkdir(parents=True, exist_ok=True)
    destino = PASTA / f"inf_mensal_cri_{ano}.zip"
    if not destino.exists():
        resp = requests.get(URL.format(ano=ano), timeout=120)
        resp.raise_for_status()
        destino.write_bytes(resp.content)
    print(f"Arquivo: {destino} ({destino.stat().st_size / 1_048_576:.1f} MB)\n")
    return destino


def explorar(caminho_zip: Path) -> None:
    with zipfile.ZipFile(caminho_zip) as z:
        for nome in z.namelist():
            with z.open(nome) as f:
                df = pd.read_csv(io.TextIOWrapper(f, encoding="latin-1"),
                                 sep=";", dtype=str, low_memory=False)
            print("=" * 80)
            print(f"{nome} | {len(df):,} linhas | {df.shape[1]} colunas")
            print("-" * 80)
            exemplo = df.iloc[0] if len(df) else pd.Series(dtype=str)
            for col in df.columns:
                preenchidas = df[col].notna().mean() * 100
                valor = str(exemplo.get(col, ""))[:40]
                print(f"  {col:<55} {preenchidas:5.1f}% | ex.: {valor}")
            print()


if __name__ == "__main__":
    ano = int(sys.argv[1]) if len(sys.argv) > 1 else 2025
    explorar(baixar(ano))
