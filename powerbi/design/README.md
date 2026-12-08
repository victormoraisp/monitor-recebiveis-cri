# Design do painel

| Arquivo | Uso |
|---|---|
| `tema_relatorio.json` | Tema do Power BI (**Exibição → Temas → Procurar temas**): paleta verde, cartões, tabelas, eixos, navegação lateral, página 1280×720 |
| `fundos/01_carteira.svg` … `fundos/05_captacao.svg` | Planos de fundo de cada página (**Formatar página → Plano de fundo da tela → Imagem**, ajuste "Ajustar"): menu lateral com o ícone da página ativa e os cartões com cantos arredondados e sombra |

O layout é montado no fundo da página (SVG) e os visuais do Power BI ficam sobre os cartões, com fundo transparente — técnica comum para painéis com acabamento de aplicativo sem sobrecarregar o relatório com formas.

A logo usada no painel não está no repositório: é marca de terceiro. O painel é um projeto independente de estudo, sem vínculo com a MRV&CO.
