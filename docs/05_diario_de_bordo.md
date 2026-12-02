# Diário de bordo

Registro cronológico da construção do projeto, com comandos executados, resultados e problemas resolvidos.

---

## 01/12/2026 — Passo 1: contas e repositório

- Contas criadas: GitHub e Supabase.
- Repositório: `victormoraisp/monitor-recebiveis-cri` (público).
- Projeto Supabase: `monitor-recebiveis`.

## 01/12/2026 — Passo 2: camadas no Supabase

**Script executado** no SQL Editor: [`sql/00_setup/01_schemas.sql`](../sql/00_setup/01_schemas.sql)

**Ocorrências:**

1. **Aviso de RLS** ao criar `bronze.etl_log`.
   - Decisão: executar habilitando RLS (ver D3 em [decisões](04_decisoes.md)).
   - Script atualizado para já incluir `alter table ... enable row level security`.
2. **Erro no painel do Supabase** (`Failed to execute 'removeChild' on 'Node'`).
   - Causa: tradução automática do Chrome no painel.
   - Solução: desativar a tradução para o site do Supabase e recarregar a página.

**Verificação:** [`sql/99_checks/01_verificacao_camadas.sql`](../sql/99_checks/01_verificacao_camadas.sql)

```
| schema_name |
| ----------- |
| bronze      |
| gold        |
| silver      |
```

## 01/12/2026 — Passo 3: ambiente local

- Estrutura inicial publicada no GitHub e clonada localmente.
- Python: **3.14.10**.

**Ocorrências:**

1. `Activate.ps1` bloqueado pela política de execução do PowerShell.
   - Solução: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`.

2. Ao atualizar o repositório (`git pull`), o Windows não conseguiu remover a pasta `sql` por estar em uso (sincronização do OneDrive).
   - Solução: responder `n` ao Git; a atualização foi concluída normalmente.
   - Conta do OneDrive desvinculada para evitar novos bloqueios.
3. Ambiente virtual descartado: dependências instaladas no Python global (ver D8 em [decisões](04_decisoes.md)).

**Pendente:** instalar dependências e testar conexão (`src/test_conexao.py`).
