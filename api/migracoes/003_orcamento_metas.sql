-- Rodar uma vez em bancos criados antes da versão 1.2 (a tabela metas ainda sem a coluna orcamento):
--   npx wrangler d1 execute fundo-do-casal --remote --file=migracoes/003_orcamento_metas.sql
ALTER TABLE metas ADD COLUMN orcamento TEXT;
