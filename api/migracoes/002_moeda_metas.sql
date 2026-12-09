-- Rodar uma vez em bancos criados antes da versão 1.1 (a tabela metas ainda sem a coluna moeda):
--   npx wrangler d1 execute fundo-do-casal --remote --file=migracoes/002_moeda_metas.sql
ALTER TABLE metas ADD COLUMN moeda TEXT NOT NULL DEFAULT 'BRL';
