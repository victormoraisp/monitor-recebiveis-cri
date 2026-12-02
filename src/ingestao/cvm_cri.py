"""Ingestão do Informe Mensal de CRI (CVM) para a camada bronze.

Carrega 3 arquivos do zip anual (geral, creditos, classe), com as colunas
usadas no projeto. Cada execução apaga e regrava os anos informados.

Execução (na raiz do projeto):
    python -m src.ingestao.cvm_cri                 # anos padrão
    python -m src.ingestao.cvm_cri 2025 2026       # anos específicos
"""
import csv
import io
import sys
import zipfile
from pathlib import Path

import pandas as pd
import requests
from sqlalchemy import text

from src.db import get_engine, registrar_log

URL = "https://dados.cvm.gov.br/dados/SECURIT/DOC/INF_MENSAL_CRI/DADOS/inf_mensal_cri_{ano}.zip"
PASTA = Path("data/cvm")
ANOS_PADRAO = [2024, 2025, 2026]

ARQUIVOS = {
    "geral": (
        "bronze.cvm_cri_geral",
        [
            "CNPJ_Emissora", "Codigo_Identificacao_Certificado", "Data_Referencia", "Versao",
            "Data_Entrega", "Numero_Emissao", "Nome_Emissao", "Quantidade_Series", "Data_Emissao",
            "Companhia_Emissora", "Agente_Fiduciario", "Tipo_Lastro", "Detalhamento_Lastro",
            "Sobrecolateralizacao", "Tipo_Retencao_Risco", "Agencia_Classificadora",
            "Patrimonio_Liquido_Emissao",
        ],
    ),
    "creditos": (
        "bronze.cvm_cri_creditos",
        [
            "CNPJ_Emissora", "Codigo_Identificacao_Certificado", "Data_Referencia", "Versao",
            "Parcelas_Atraso", "Concentracao", "Creditos_Natureza_Economica",
            "Creditos_Incorporacao_Imobiliaria", "Creditos_Alugueis", "Creditos_Aquisicao_Imoveis",
            "Creditos_Loteamento", "Creditos_Multipropriedade", "Creditos_Home_Equity",
            "Creditos_Outros", "A_Vencer", "A_Vencer_Ate30Dias", "A_Vencer_31a60Dias",
            "A_Vencer_61a90Dias", "A_Vencer_91a120Dias", "A_Vencer_121a150Dias",
            "A_Vencer_151a180Dias", "A_Vencer_181a360Dias", "A_Vencer_Acima361Dias", "Nao_Pagos",
            "Nao_Pagos_Ate30Dias", "Nao_Pagos_31a60Dias", "Nao_Pagos_61a90Dias",
            "Nao_Pagos_91a120Dias", "Nao_Pagos_121a150Dias", "Nao_Pagos_151a180Dias",
            "Nao_Pagos_181a360Dias", "Nao_Pagos_Acima361Dias", "Pre_Pagamentos",
            "Pre_Pagamento_Lastro", "Duration_Carteira", "Maior_Devedor", "Cinco_Maiores_Devedores",
        ],
    ),
    "classe": (
        "bronze.cvm_cri_classe",
        [
            "CNPJ_Emissora", "Codigo_Identificacao_Certificado", "Data_Referencia", "Versao", "Classe",
            "Numero_Serie", "Tipo_Oferta", "Codigo_CETIP", "Codigo_ISIN", "Data_Vencimento",
            "Situacao", "Total_Integralizado", "Taxa_Juros", "Pagamento_Periodicidade",
            "Quantidade_Certificados", "Valor_Certificados", "Rendimentos", "Amortizacoes",
            "Rentabilidade", "Classificacao_Risco_Atual",
        ],
    ),
}


def baixar(ano: int) -> Path:
    """Baixa o zip do ano (sempre de novo: a CVM atualiza os arquivos semanalmente)."""
    PASTA.mkdir(parents=True, exist_ok=True)
    destino = PASTA / f"inf_mensal_cri_{ano}.zip"
    resp = requests.get(URL.format(ano=ano), timeout=180)
    resp.raise_for_status()
    destino.write_bytes(resp.content)
    return destino


def _ler(z: zipfile.ZipFile, nome: str, **opcoes) -> pd.DataFrame:
    with z.open(nome) as f:
        return pd.read_csv(io.TextIOWrapper(f, encoding="latin-1"), sep=";", dtype=str,
                           low_memory=False, **opcoes)


def ler_csv(z: zipfile.ZipFile, chave: str, ano: int, colunas: list[str]) -> pd.DataFrame:
    nome = f"inf_mensal_cri_{chave}_{ano}.csv"
    try:
        df = _ler(z, nome)
    except pd.errors.ParserError:
        # Aspas sem fechamento em campos de texto livre (ex.: taxa) quebram a leitura padrão.
        # A CVM não usa aspas como delimitador: lê as aspas como caractere comum.
        # Se alguma linha ficar com colunas a mais, a leitura falha (on_bad_lines="error").
        print(f"       {nome}: aspas sem fechamento; relendo com quoting=QUOTE_NONE")
        df = _ler(z, nome, quoting=csv.QUOTE_NONE, on_bad_lines="error")
    df = df.reindex(columns=colunas)          # coluna ausente em algum ano vira nula
    df.columns = [c.lower() for c in df.columns]
    df["ano_arquivo"] = ano
    return df


def carregar_ano(engine, ano: int) -> None:
    caminho = baixar(ano)
    with zipfile.ZipFile(caminho) as z:
        for chave, (tabela, colunas) in ARQUIVOS.items():
            linhas = 0
            try:
                df = ler_csv(z, chave, ano, colunas)
                schema, nome_tabela = tabela.split(".")
                with engine.begin() as conn:      # delete + insert na mesma transação
                    conn.execute(text(f"delete from {tabela} where ano_arquivo = :ano"), {"ano": ano})
                    df.to_sql(nome_tabela, conn, schema=schema, if_exists="append",
                              index=False, method="multi", chunksize=1000)
                linhas = len(df)
                registrar_log(engine, "cvm_cri", tabela, linhas, "sucesso", f"ano {ano}")
                print(f"[OK]   {ano} | {tabela:<26} | {linhas:>7,} linhas")
            except Exception as erro:
                registrar_log(engine, "cvm_cri", tabela, linhas, "erro", f"ano {ano}: {str(erro)[:450]}")
                print(f"[ERRO] {ano} | {tabela:<26} | {erro}")


def main() -> None:
    anos = [int(a) for a in sys.argv[1:]] or ANOS_PADRAO
    engine = get_engine()
    for ano in anos:
        carregar_ano(engine, ano)


if __name__ == "__main__":
    main()
