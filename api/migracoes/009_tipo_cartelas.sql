-- Rodar uma vez em bancos em que a tabela cartelas ainda não tem a coluna tipo (o publicar.ps1 roda sozinho):
--   npx.cmd wrangler d1 execute fundo-do-casal --remote --file=migracoes/009_tipo_cartelas.sql
-- 'cartela' (a cartela da viagem) ou 'semanas' (desafio das 52 semanas: uma casa por semana, que cresce a cada semana).
ALTER TABLE cartelas ADD COLUMN tipo TEXT NOT NULL DEFAULT 'cartela';
