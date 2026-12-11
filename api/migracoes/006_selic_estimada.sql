-- Rodar uma vez em bancos em que a tabela selic ainda não tem a coluna estimada (o publicar.ps1 roda sozinho):
--   npx.cmd wrangler d1 execute fundo-do-casal --remote --file=migracoes/006_selic_estimada.sql
-- Dia estimado = o servidor preencheu com a Selic atual porque o Banco Central recusou a Cloudflare;
-- o selic_historico.ps1 troca pelo número real.
ALTER TABLE selic ADD COLUMN estimada INTEGER NOT NULL DEFAULT 0;
