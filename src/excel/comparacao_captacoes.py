"""Gera a planilha de comparação de captações (excel/comparacao_captacoes.xlsx).

Compara três estruturas para o mesmo montante e prazo:
    1. CRI IPCA+   (spread mediano de CRI sênior, CVM)
    2. CRI CDI+    (spread mediano de CRI sênior, CVM)
    3. Dívida bancária CDI+ (premissa editável, com IOF e tarifa)

Tudo é calculado com fórmulas do Excel (TIR, VPL, referências entre abas):
alterar uma premissa recalcula a planilha inteira.

Execução (na raiz do projeto):
    python -m src.excel.comparacao_captacoes              # taxas atuais da gold (Supabase)
    python -m src.excel.comparacao_captacoes --sem-banco  # taxas de referência fixas do script
"""
import sys
from datetime import date
from pathlib import Path

from openpyxl import Workbook
from openpyxl.chart import LineChart, Reference
from openpyxl.chart.series import SeriesLabel
from openpyxl.comments import Comment
from openpyxl.formatting.rule import FormulaRule
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side

ARQUIVO = Path("excel/comparacao_captacoes.xlsx")

# Taxas de referência (usadas com --sem-banco ou se a gold não responder).
# Valores de gold.vw_referencia_captacao em 08/12/2026 (diário de bordo, passo 13).
REFERENCIA = {
    "referencia_cvm": "2026-10-01",
    "spread_ipca": 0.0930, "spread_cdi": 0.0350,
    "ipca_12m": 0.0463, "cdi_aa": 0.1365,
    "data_ipca": "out/2026", "data_cdi": "nov/2026",
    "origem": "gold.vw_referencia_captacao em 08/12/2026 (valores fixados no script)",
}

# ---------------------------------------------------------------------------
# Estilos
# ---------------------------------------------------------------------------
FONTE = "Arial"
AZUL = Font(name=FONTE, color="0000FF")                 # premissas editáveis
PRETO = Font(name=FONTE, color="000000")                # fórmulas
VERDE = Font(name=FONTE, color="008000")                # links para outra aba
NEGRITO = Font(name=FONTE, bold=True)
TITULO = Font(name=FONTE, bold=True, size=14)
CABECALHO = Font(name=FONTE, bold=True, color="FFFFFF")
FUNDO_CAB = PatternFill("solid", fgColor="1F3864")
FUNDO_CHAVE = PatternFill("solid", fgColor="FFFF00")
FUNDO_RESULT = PatternFill("solid", fgColor="E2EFDA")
BORDA = Border(bottom=Side(style="thin", color="BFBFBF"))

PCT = '0.00%;(0.00%);"-"'
PCT4 = '0.0000%;(0.0000%);"-"'
MOEDA = '#,##0;(#,##0);"-"'
MOEDA_MI = '#,##0.0,,;(#,##0.0,,);"-"'
INTEIRO = '0'


def obter_premissas() -> dict:
    """Lê gold.vw_referencia_captacao; em caso de falha usa REFERENCIA."""
    if "--sem-banco" in sys.argv:
        return dict(REFERENCIA)
    try:
        from sqlalchemy import text
        from src.db import get_engine
        with get_engine().connect() as conn:
            linhas = conn.execute(text("""
                select indexador, referencia_cvm, spread_mediano, indexador_aa, data_indexador
                from gold.vw_referencia_captacao
            """)).mappings().all()
        dados = {l["indexador"]: l for l in linhas}
        return {
            "referencia_cvm": str(dados["IPCA"]["referencia_cvm"]),
            "spread_ipca": float(dados["IPCA"]["spread_mediano"]) / 100,
            "spread_cdi": float(dados["CDI"]["spread_mediano"]) / 100,
            "ipca_12m": float(dados["IPCA"]["indexador_aa"]) / 100,
            "cdi_aa": float(dados["CDI"]["indexador_aa"]) / 100,
            "data_ipca": str(dados["IPCA"]["data_indexador"]),
            "data_cdi": str(dados["CDI"]["data_indexador"]),
            "origem": "gold.vw_referencia_captacao (Supabase)",
        }
    except Exception as erro:                       # noqa: BLE001
        print(f"[AVISO] gold indisponível ({erro}); usando taxas de referência do script.")
        return dict(REFERENCIA)


def cabecalho(ws, linha: int, colunas: list[str], larguras: list[int] | None = None) -> None:
    for i, texto in enumerate(colunas, start=1):
        c = ws.cell(row=linha, column=i, value=texto)
        c.font, c.fill = CABECALHO, FUNDO_CAB
        c.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)
    if larguras:
        for i, w in enumerate(larguras, start=1):
            ws.column_dimensions[ws.cell(row=1, column=i).column_letter].width = w


# ---------------------------------------------------------------------------
# Abas
# ---------------------------------------------------------------------------
def aba_leia_me(wb, p: dict) -> None:
    ws = wb.active
    ws.title = "Leia-me"
    ws.column_dimensions["A"].width = 110
    linhas = [
        ("Comparação de captações — CRI IPCA+ × CRI CDI+ × Dívida bancária", TITULO),
        (f"Gerada em {date.today():%d/%m/%Y} · Taxas: {p['origem']}", PRETO),
        ("", None),
        ("Objetivo", NEGRITO),
        ("Comparar o custo efetivo de três estruturas de captação para o mesmo montante e prazo, com fórmulas do Excel.", PRETO),
        ("", None),
        ("Legenda de cores", NEGRITO),
        ("Texto azul: premissa editável (digite aqui)", AZUL),
        ("Texto preto: fórmula (não editar)", PRETO),
        ("Texto verde: valor vindo de outra aba", VERDE),
        ("Fundo amarelo: premissas-chave da comparação", PRETO),
        ("", None),
        ("Abas", NEGRITO),
        ("Premissas — montante, prazo, carência, indexadores, spreads e custos.", PRETO),
        ("Fluxo CRI IPCA / Fluxo CRI CDI / Fluxo Divida — fluxo mensal (SAC após a carência; juros pagos na carência).", PRETO),
        ("Comparativo — TIR (custo efetivo), custo real, equivalente em CDI+, VPL a CDI, ranking e gráfico do saldo devedor.", PRETO),
        ("Cenários — sensibilidade do custo ao IPCA e ao CDI e opção mais barata em cada combinação.", PRETO),
        ("", None),
        ("Premissas e limitações", NEGRITO),
        ("• Spreads de CRI = mediana das séries sênior com taxa válida no último Informe Mensal da CVM; não são cotação de mercado para um emissor específico.", PRETO),
        ("• IPCA e CDI projetados constantes no prazo (IPCA acumulado 12 meses e CDI do último dia disponível).", PRETO),
        ("• Custos do CRI (estruturação, securitizadora, agente fiduciário, registro, distribuição) e da dívida (IOF, tarifa) são premissas editáveis.", PRETO),
        ("• IOF da dívida: alíquota diária limitada a 365 dias + adicional; CRI não tem IOF para o emissor nesta simplificação.", PRETO),
        ("• Aba Cenários: custo ≈ (1 + indexador) × (1 + spread) − 1 + carregamento de custos do caso-base (aproximação de primeira ordem).", PRETO),
        ("• Sem efeitos tributários (dedutibilidade de juros) e sem garantias/covenants, que diferem entre as estruturas.", PRETO),
        ("", None),
        ("Como atualizar", NEGRITO),
        ("python -m src.excel.comparacao_captacoes   (lê as taxas atuais de gold.vw_referencia_captacao)", PRETO),
    ]
    for i, (texto, fonte) in enumerate(linhas, start=1):
        c = ws.cell(row=i, column=1, value=texto)
        if fonte:
            c.font = fonte
        if texto.startswith("Fundo amarelo"):
            c.fill = FUNDO_CHAVE


def aba_premissas(wb, p: dict):
    ws = wb.create_sheet("Premissas")
    ws["A1"] = "Premissas da comparação"
    ws["A1"].font = TITULO
    cabecalho(ws, 3, ["Premissa", "Valor", "Unidade", "Fonte / observação"], [44, 18, 12, 80])

    itens = [  # linha, rótulo, valor, formato, unidade, fonte, editável, chave
        (4, "Montante captado", 100_000_000, MOEDA, "R$", "Premissa definida no projeto", True, True),
        (5, "Prazo total", 60, INTEIRO, "meses", "Premissa definida no projeto", True, True),
        (6, "Carência de principal", 12, INTEIRO, "meses", "Juros pagos mensalmente na carência", True, False),
        (7, "IPCA projetado", p["ipca_12m"], PCT, "a.a.", f"IPCA acumulado 12 meses até {p['data_ipca']} (BCB SGS 433)", True, True),
        (8, "CDI projetado", p["cdi_aa"], PCT, "a.a.", f"CDI anualizado 252 d.u. em {p['data_cdi']} (BCB SGS 12)", True, True),
        (9, "Spread CRI IPCA+", p["spread_ipca"], PCT, "a.a.", f"Mediana CRI sênior IPCA+, CVM ref. {p['referencia_cvm']}", True, True),
        (10, "Spread CRI CDI+", p["spread_cdi"], PCT, "a.a.", f"Mediana CRI sênior 100% CDI+, CVM ref. {p['referencia_cvm']}", True, True),
        (11, "Spread dívida bancária CDI+", 0.0280, PCT, "a.a.", "Premissa: capital de giro/CCB para incorporadora de grande porte (editar)", True, True),
        (12, "Custo inicial do CRI", 0.0150, PCT, "do montante", "Premissa: estruturação, distribuição e registro", True, False),
        (13, "Custo recorrente do CRI", 0.0030, PCT, "a.a. s/ saldo", "Premissa: securitizadora, agente fiduciário, custódia", True, False),
        (14, "IOF adicional", 0.0038, PCT, "do montante", "Decreto 6.306/2007 (alíquota adicional)", True, False),
        (15, "IOF diário (PJ)", 0.000041, PCT4, "ao dia", "Decreto 6.306/2007; limitado a 365 dias", True, False),
        (17, "Tarifa de estruturação bancária", 0.0050, PCT, "do montante", "Premissa (editar)", True, False),
    ]
    for linha, rotulo, valor, fmt, unidade, fonte, editavel, chave in itens:
        ws.cell(row=linha, column=1, value=rotulo).font = PRETO
        c = ws.cell(row=linha, column=2, value=valor)
        c.number_format, c.font = fmt, AZUL if editavel else PRETO
        if chave:
            c.fill = FUNDO_CHAVE
        ws.cell(row=linha, column=3, value=unidade).font = PRETO
        ws.cell(row=linha, column=4, value=fonte).font = PRETO

    formulas = [  # linha, rótulo, fórmula, formato, unidade, observação
        (16, "IOF total da dívida", "=B14+B15*MIN(365,B5*30)", PCT, "do montante", "Adicional + diário (teto de 365 dias)"),
        (18, "Taxa de desconto (VPL)", "=B8", PCT, "a.a.", "Custo de oportunidade = CDI"),
        (20, "IPCA mensal", "=(1+B7)^(1/12)-1", PCT4, "a.m.", ""),
        (21, "Spread mensal CRI IPCA+", "=(1+B9)^(1/12)-1", PCT4, "a.m.", ""),
        (22, "Taxa mensal CRI CDI+", "=((1+B8)*(1+B10))^(1/12)-1", PCT4, "a.m.", "(1 + CDI) × (1 + spread)"),
        (23, "Taxa mensal dívida bancária", "=((1+B8)*(1+B11))^(1/12)-1", PCT4, "a.m.", "(1 + CDI) × (1 + spread)"),
        (24, "Custo recorrente mensal do CRI", "=B13/12", PCT4, "a.m.", ""),
        (25, "Taxa de desconto mensal", "=(1+B18)^(1/12)-1", PCT4, "a.m.", ""),
    ]
    ws["A19"] = "Taxas mensais (calculadas)"
    ws["A19"].font = NEGRITO
    for linha, rotulo, formula, fmt, unidade, obs in formulas:
        ws.cell(row=linha, column=1, value=rotulo).font = PRETO
        c = ws.cell(row=linha, column=2, value=formula)
        c.number_format, c.font = fmt, PRETO
        ws.cell(row=linha, column=3, value=unidade).font = PRETO
        ws.cell(row=linha, column=4, value=obs).font = PRETO
    ws["B11"].comment = Comment("Premissa editável: spread de mercado de dívida bancária para o emissor.", "Projeto")
    ws.freeze_panes = "A4"
    return ws


def aba_fluxo(wb, nome: str, tipo: str):
    """tipo: 'ipca' | 'cdi' | 'divida'."""
    ws = wb.create_sheet(nome)
    titulos = {"ipca": "CRI IPCA+", "cdi": "CRI CDI+", "divida": "Dívida bancária CDI+"}
    ws["A1"] = f"Fluxo mensal — {titulos[tipo]} (R$)"
    ws["A1"].font = TITULO
    ws["A2"] = "Perspectiva do emissor: entrada no mês 0 (líquida de custos iniciais), saídas nos meses seguintes."
    ws["A2"].font = PRETO
    cabecalho(ws, 4, ["Mês", "Saldo inicial", "Correção monetária", "Saldo corrigido", "Juros",
                      "Amortização", "Custos recorrentes", "Pagamento total", "Saldo final", "Fluxo de caixa"],
              [8, 18, 18, 18, 16, 16, 16, 18, 18, 18])

    taxa = {"ipca": "Premissas!$B$21", "cdi": "Premissas!$B$22", "divida": "Premissas!$B$23"}[tipo]
    custo_inicial = {"ipca": "Premissas!$B$12", "cdi": "Premissas!$B$12",
                     "divida": "(Premissas!$B$16+Premissas!$B$17)"}[tipo]

    # mês 0
    ws["A5"] = 0
    ws["I5"] = "=Premissas!$B$4"
    ws["J5"] = f"=Premissas!$B$4*(1-{custo_inicial})"
    for col in "IJ":
        ws[f"{col}5"].font, ws[f"{col}5"].number_format = VERDE, MOEDA

    for mes in range(1, 61):
        r = 5 + mes
        ws[f"A{r}"] = mes
        ws[f"B{r}"] = f"=IF(A{r}>Premissas!$B$5,0,I{r - 1})"
        ws[f"C{r}"] = f"=B{r}*Premissas!$B$20" if tipo == "ipca" else 0
        ws[f"D{r}"] = f"=B{r}+C{r}"
        ws[f"E{r}"] = f"=D{r}*{taxa}"
        ws[f"F{r}"] = f"=IF(A{r}<=Premissas!$B$6,0,IF(A{r}>Premissas!$B$5,0,D{r}/(Premissas!$B$5-A{r}+1)))"
        ws[f"G{r}"] = f"=B{r}*Premissas!$B$24" if tipo in ("ipca", "cdi") else 0
        ws[f"H{r}"] = f"=E{r}+F{r}+G{r}"
        ws[f"I{r}"] = f"=D{r}-F{r}"
        ws[f"J{r}"] = f"=-H{r}"
        for col in "BCDEFGHIJ":
            ws[f"{col}{r}"].number_format, ws[f"{col}{r}"].font = MOEDA, PRETO
    ultima = 65

    # resumo
    ws["L4"], ws["M4"] = "Resumo", ""
    ws["L4"].font, ws["L4"].fill = CABECALHO, FUNDO_CAB
    ws["M4"].fill = FUNDO_CAB
    resumo = [
        (5, "TIR mensal", f"=IRR(J5:J{ultima},0.01)", PCT4),
        (6, "Custo efetivo (TIR) a.a.", "=(1+M5)^12-1", PCT),
        (7, "VPL a CDI (R$)", f"=J5+NPV(Premissas!$B$25,J6:J{ultima})", MOEDA),
        (8, "Total pago (R$)", f"=SUM(H6:H{ultima})", MOEDA),
        (9, "Juros + correção pagos (R$)", f"=SUM(E6:E{ultima})+SUM(C6:C{ultima})", MOEDA),
        (10, "Custos (iniciais + recorrentes) (R$)", f"=Premissas!$B$4-J5+SUM(G6:G{ultima})", MOEDA),
        (11, "Saldo final (checagem = 0)", f"=I{ultima}", MOEDA),
    ]
    for linha, rotulo, formula, fmt in resumo:
        ws[f"L{linha}"] = rotulo
        ws[f"L{linha}"].font = PRETO
        ws[f"M{linha}"] = formula
        ws[f"M{linha}"].number_format, ws[f"M{linha}"].font = fmt, PRETO
    ws["M6"].fill = FUNDO_RESULT
    ws.column_dimensions["K"].width = 3
    ws.column_dimensions["L"].width = 36
    ws.column_dimensions["M"].width = 18
    ws.freeze_panes = "B5"
    return ws


def aba_comparativo(wb):
    ws = wb.create_sheet("Comparativo")
    ws["A1"] = "Comparativo das estruturas de captação"
    ws["A1"].font = TITULO
    ws["A2"] = "=\"Montante R$ \"&TEXT(Premissas!B4/1000000,\"#,##0\")&\" mi · \"&Premissas!B5&\" meses · carência de \"&Premissas!B6&\" meses\""
    ws["A2"].font = PRETO
    cabecalho(ws, 4, ["Estrutura", "Custo efetivo a.a. (TIR)", "Custo real a.a. (acima do IPCA)",
                      "Equivalente CDI + a.a.", "Total pago (R$ mi)", "VPL a CDI (R$ mi)", "Ranking (1 = menor custo)"],
              [30, 20, 22, 20, 18, 18, 18])
    opcoes = [(5, "CRI IPCA+", "'Fluxo CRI IPCA'"), (6, "CRI CDI+", "'Fluxo CRI CDI'"),
              (7, "Dívida bancária CDI+", "'Fluxo Divida'")]
    for r, nome, aba in opcoes:
        ws[f"A{r}"] = nome
        ws[f"B{r}"] = f"={aba}!$M$6"
        ws[f"C{r}"] = f"=(1+B{r})/(1+Premissas!$B$7)-1"
        ws[f"D{r}"] = f"=(1+B{r})/(1+Premissas!$B$8)-1"
        ws[f"E{r}"] = f"={aba}!$M$8"
        ws[f"F{r}"] = f"={aba}!$M$7"
        ws[f"G{r}"] = f"=RANK(B{r},$B$5:$B$7,1)"
        ws[f"A{r}"].font = NEGRITO
        for col, fmt, fonte in [("B", PCT, VERDE), ("C", PCT, PRETO), ("D", PCT, PRETO),
                                ("E", MOEDA_MI, VERDE), ("F", MOEDA_MI, VERDE), ("G", INTEIRO, PRETO)]:
            ws[f"{col}{r}"].number_format, ws[f"{col}{r}"].font = fmt, fonte
            ws[f"{col}{r}"].border = BORDA
    ws["A9"] = "=\"Menor custo efetivo: \"&INDEX(A5:A7,MATCH(MIN(B5:B7),B5:B7,0))&\" (\"&TEXT(MIN(B5:B7),\"0.00%\")&\" a.a.)\""
    ws["A9"].font = NEGRITO
    ws["A9"].fill = FUNDO_RESULT
    ws["A10"] = "=\"Diferença entre a mais cara e a mais barata: \"&TEXT((MAX(B5:B7)-MIN(B5:B7))*10000,\"0\")&\" bps a.a.\""
    ws["A10"].font = PRETO
    ws["A11"] = "VPL a CDI positivo: a estrutura custa menos que o CDI de oportunidade; negativo: custa mais."
    ws["A11"].font = PRETO
    ws["A12"] = "Custo do CRI IPCA+ depende do IPCA realizado: ver a aba Cenários."
    ws["A12"].font = PRETO

    graf = LineChart()
    graf.title = "Saldo devedor por mês (R$)"
    graf.y_axis.title = "Saldo (R$)"
    graf.x_axis.title = "Mês"
    graf.height, graf.width = 9, 22
    for aba, rotulo in [("Fluxo CRI IPCA", "CRI IPCA+"), ("Fluxo CRI CDI", "CRI CDI+"), ("Fluxo Divida", "Dívida bancária")]:
        dados = Reference(wb[aba], min_col=9, min_row=5, max_row=65)
        graf.add_data(dados, titles_from_data=False)
        graf.series[-1].tx = SeriesLabel(v=rotulo)
    graf.set_categories(Reference(wb["Fluxo CRI IPCA"], min_col=1, min_row=5, max_row=65))
    graf.roundedCorners = False
    graf.legend.overlay = False
    graf.title.overlay = False
    graf.x_axis.title.overlay = False
    graf.y_axis.title.overlay = False
    graf.x_axis.delete = False
    graf.y_axis.delete = False
    graf.y_axis.number_format = '#,##0,,"mi"'
    ws.add_chart(graf, "A14")
    return ws


def aba_cenarios(wb):
    ws = wb.create_sheet("Cenários")
    ws["A1"] = "Sensibilidade do custo efetivo ao IPCA e ao CDI"
    ws["A1"].font = TITULO
    ws["A2"] = ("Aproximação: custo ≈ (1 + indexador) × (1 + spread) − 1 + carregamento de custos do caso-base. "
                "Valores em azul podem ser alterados.")
    ws["A2"].font = PRETO
    for col, w in zip("ABCDEFGH", [30, 14, 14, 14, 14, 14, 3, 30]):
        ws.column_dimensions[col].width = w

    # carregamento de custos do caso-base
    cabecalho(ws, 4, ["Carregamento de custos (caso-base)", "a.a."])
    base = [(5, "CRI IPCA+", "=Comparativo!B5-((1+Premissas!B7)*(1+Premissas!B9)-1)"),
            (6, "CRI CDI+", "=Comparativo!B6-((1+Premissas!B8)*(1+Premissas!B10)-1)"),
            (7, "Dívida bancária CDI+", "=Comparativo!B7-((1+Premissas!B8)*(1+Premissas!B11)-1)")]
    for r, nome, f in base:
        ws[f"A{r}"], ws[f"B{r}"] = nome, f
        ws[f"B{r}"].number_format, ws[f"B{r}"].font = PCT, PRETO

    # tabela 1: CRI IPCA+ x IPCA
    cabecalho(ws, 9, ["IPCA a.a.", "Custo CRI IPCA+"])
    for i, ipca in enumerate([0.03, 0.04, 0.05, 0.06, 0.07]):
        r = 10 + i
        ws[f"A{r}"] = ipca
        ws[f"A{r}"].number_format, ws[f"A{r}"].font = PCT, AZUL
        ws[f"B{r}"] = f"=(1+A{r})*(1+Premissas!$B$9)-1+$B$5"
        ws[f"B{r}"].number_format, ws[f"B{r}"].font = PCT, PRETO

    # tabela 2: CDI x estruturas pós
    ws["D9"], ws["E9"], ws["F9"] = "CDI a.a.", "Custo CRI CDI+", "Custo dívida"
    for c in ("D9", "E9", "F9"):
        ws[c].font, ws[c].fill = CABECALHO, FUNDO_CAB
        ws[c].alignment = Alignment(horizontal="center", wrap_text=True)
    for i, cdi in enumerate([0.10, 0.115, 0.13, 0.145, 0.16]):
        r = 10 + i
        ws[f"D{r}"] = cdi
        ws[f"D{r}"].number_format, ws[f"D{r}"].font = PCT, AZUL
        ws[f"E{r}"] = f"=(1+D{r})*(1+Premissas!$B$10)-1+$B$6"
        ws[f"F{r}"] = f"=(1+D{r})*(1+Premissas!$B$11)-1+$B$7"
        for col in "EF":
            ws[f"{col}{r}"].number_format, ws[f"{col}{r}"].font = PCT, PRETO

    # tabela 3: opção mais barata por combinação
    ws["A17"] = "Estrutura de menor custo por combinação de IPCA (linhas) e CDI (colunas)"
    ws["A17"].font = NEGRITO
    ws["A18"] = "IPCA \\ CDI"
    ws["A18"].font, ws["A18"].fill = CABECALHO, FUNDO_CAB
    cols_cdi = "BCDEF"
    for j, cdi in enumerate([0.10, 0.115, 0.13, 0.145, 0.16]):
        c = ws[f"{cols_cdi[j]}18"]
        c.value, c.number_format, c.font, c.fill = cdi, PCT, Font(name=FONTE, bold=True, color="FFFF00"), FUNDO_CAB
    for i, ipca in enumerate([0.03, 0.04, 0.05, 0.06, 0.07]):
        r = 19 + i
        ws[f"A{r}"] = ipca
        ws[f"A{r}"].number_format, ws[f"A{r}"].font = PCT, AZUL
        for j in range(5):
            col = cols_cdi[j]
            ipca_c, cdi_c = f"$A{r}", f"{col}$18"
            c_ipca = f"((1+{ipca_c})*(1+Premissas!$B$9)-1+$B$5)"
            c_cdi = f"((1+{cdi_c})*(1+Premissas!$B$10)-1+$B$6)"
            c_div = f"((1+{cdi_c})*(1+Premissas!$B$11)-1+$B$7)"
            ws[f"{col}{r}"] = (f"=IF({c_ipca}<=MIN({c_cdi},{c_div}),\"CRI IPCA+\","
                               f"IF({c_cdi}<={c_div},\"CRI CDI+\",\"Dívida\"))")
            ws[f"{col}{r}"].font = PRETO
            ws[f"{col}{r}"].alignment = Alignment(horizontal="center")
    for texto, cor in [("CRI IPCA+", "C6E0B4"), ("CRI CDI+", "BDD7EE"), ("Dívida", "F8CBAD")]:
        ws.conditional_formatting.add("B19:F23", FormulaRule(formula=[f'B19="{texto}"'],
                                                             fill=PatternFill("solid", fgColor=cor)))
    ws["A25"] = "Linha de equilíbrio: o CRI IPCA+ fica mais barato quando o IPCA realizado é baixo o suficiente em relação ao CDI."
    ws["A25"].font = PRETO
    return ws


def gerar() -> Path:
    p = obter_premissas()
    wb = Workbook()
    aba_leia_me(wb, p)
    aba_premissas(wb, p)
    aba_fluxo(wb, "Fluxo CRI IPCA", "ipca")
    aba_fluxo(wb, "Fluxo CRI CDI", "cdi")
    aba_fluxo(wb, "Fluxo Divida", "divida")
    aba_comparativo(wb)
    aba_cenarios(wb)
    ARQUIVO.parent.mkdir(parents=True, exist_ok=True)
    wb.save(ARQUIVO)
    print(f"[OK]   {ARQUIVO} gerado · taxas: {p['origem']}")
    print(f"       IPCA 12m {p['ipca_12m']:.2%} · CDI {p['cdi_aa']:.2%} · "
          f"spread IPCA+ {p['spread_ipca']:.2%} · spread CDI+ {p['spread_cdi']:.2%}")
    return ARQUIVO


if __name__ == "__main__":
    gerar()
