-- Rodar uma vez em bancos em que a tabela metas ainda não tem a coluna ipca_desde (o publicar.ps1 roda sozinho):
--   npx.cmd wrangler d1 execute fundo-do-casal --remote --file=migracoes/007_ipca_metas.sql
-- Metas em reais com corrigir_ipca = 1: o valor digitado vale em preços do mês ipca_desde (AAAA-MM) e o app soma
-- a inflação de cada ano que acaba.
ALTER TABLE metas ADD COLUMN ipca_desde TEXT;
