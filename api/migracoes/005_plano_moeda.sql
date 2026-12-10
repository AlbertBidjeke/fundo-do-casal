-- Rodar uma vez em bancos criados antes da versão 1.2.0 (a tabela metas ainda sem a coluna plano_moeda):
--   npx.cmd wrangler d1 execute fundo-do-casal --remote --file=migracoes/005_plano_moeda.sql
-- As tabelas novas (checklist, investimentos, inv_movimentos) vêm do schema.sql.
ALTER TABLE metas ADD COLUMN plano_moeda TEXT;
ALTER TABLE metas ADD COLUMN criado_por INTEGER;
