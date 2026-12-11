-- Rodar uma vez em bancos em que a tabela metas ainda não tem a coluna pausa (o publicar.ps1 roda sozinho):
--   npx.cmd wrangler d1 execute fundo-do-casal --remote --file=migracoes/008_pausa_metas.sql
-- Meta pausada (JSON): {"desde": "AAAA-MM", "ate": "AAAA-MM" (o mês em que ela volta), "centavos": a parte do fundo
-- que ela tinha ao pausar}. Durante a pausa o app deixa a meta com essa parte e tira ela do combinado e do ritmo.
ALTER TABLE metas ADD COLUMN pausa TEXT;
