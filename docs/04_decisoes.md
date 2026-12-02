# Registro de decisões

| # | Data | Decisão | Motivo |
|---|---|---|---|
| D1 | 01/12/2026 | Arquitetura medalhão (bronze, silver, gold) | Separa dado bruto, tratado e analítico; facilita auditoria e reprocessamento |
| D2 | 01/12/2026 | Supabase (Postgres) como banco | Postgres gerenciado, gratuito, com SQL Editor e conexão nativa no Power BI |
| D3 | 01/12/2026 | RLS ativo em todas as tabelas, sem políticas | Bloqueia acesso pela API pública (`anon`/`authenticated`); o dono das tabelas segue com acesso |
| D4 | 01/12/2026 | Conexão via Session pooler | Conexão direta do Supabase é IPv6; o pooler funciona em redes IPv4 |
| D5 | 01/12/2026 | Scripts SQL numerados e idempotentes | Banco reconstruível do zero, em ordem, sem erro em reexecução |
| D6 | 01/12/2026 | Carteira de clientes sintética | Dados reais de carteira não são públicos |
| D7 | 01/12/2026 | Credenciais somente em `.env` (fora do git) | Segurança; `.env.example` documenta o formato |
| D8 | 01/12/2026 | Dependências instaladas no Python global, sem ambiente virtual | Escolha do autor para simplificar o ambiente local; `requirements.txt` mantém a lista de pacotes |
