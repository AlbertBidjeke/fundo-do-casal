-- Banco de dados do Fundo do Casal (Cloudflare D1 / SQLite)
-- Valores em dinheiro sempre em centavos (inteiro), nunca em ponto flutuante.

CREATE TABLE IF NOT EXISTS pessoas (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  email TEXT NOT NULL UNIQUE,               -- identificador interno (ex.: "albert"), não precisa ser e-mail
  nome TEXT NOT NULL,
  foto TEXT,
  dia_lembrete INTEGER NOT NULL DEFAULT 5,  -- 1 a 28: dia fixo; 101 a 105: 1º a 5º dia útil; 199: último dia útil
  lembrete_ativo INTEGER NOT NULL DEFAULT 1,
  valores_rapidos TEXT NOT NULL DEFAULT '[10000,15000,20000]',
  criado_em TEXT NOT NULL DEFAULT (datetime('now')),
  cor TEXT,                                 -- cor escolhida pela pessoa no app (verde, rosa, azul...); null: a de sempre
  apelido TEXT,                             -- apelido carinhoso dado pela outra pessoa (aparece no lugar do nome)
  aniversario TEXT                          -- MM-DD, opcional (vira lembrete e sugestão de meta de presente)
);

-- Aportes, saques e meses sem aporte.
CREATE TABLE IF NOT EXISTS movimentos (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  pessoa_id INTEGER NOT NULL REFERENCES pessoas(id),
  ativo TEXT NOT NULL DEFAULT 'TESOURO_RESERVA',
  data TEXT NOT NULL,                       -- AAAA-MM-DD
  tipo TEXT NOT NULL CHECK (tipo IN ('aporte', 'saque', 'pulo')),
  valor_centavos INTEGER NOT NULL DEFAULT 0 CHECK (valor_centavos >= 0),
  status TEXT NOT NULL DEFAULT 'estimado' CHECK (status IN ('estimado', 'confirmado')),
  origem TEXT NOT NULL DEFAULT 'manual',    -- lembrete | manual | b3 | wise
  obs TEXT,
  criado_em TEXT NOT NULL DEFAULT (datetime('now')),
  atualizado_em TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX IF NOT EXISTS idx_mov_data ON movimentos(data);

-- Metas: dono = 'casal' ou o id da pessoa.
CREATE TABLE IF NOT EXISTS metas (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  dono TEXT NOT NULL DEFAULT 'casal',
  nome TEXT NOT NULL,
  icone TEXT NOT NULL DEFAULT 'savings',
  alvo_centavos INTEGER NOT NULL CHECK (alvo_centavos > 0),
  prazo TEXT NOT NULL,                      -- AAAA-MM (9999-12: meta sem prazo)
  corrigir_ipca INTEGER NOT NULL DEFAULT 0,  -- metas em reais: o valor sobe todo janeiro com a inflação (IPCA)
  ipca_desde TEXT,                          -- AAAA-MM dos preços do valor da meta (a correção conta dali em diante)
  pausa TEXT,                               -- meta pausada (JSON): desde, ate (mês em que volta) e centavos (parte do fundo ao pausar)
  moeda TEXT NOT NULL DEFAULT 'BRL',        -- moeda do valor da meta (BRL, USD, CLP...)
  orcamento TEXT,                           -- orçamento da viagem (JSON), opcional
  ida TEXT,                                 -- data da ida da viagem (AAAA-MM-DD), opcional
  plano_moeda TEXT,                         -- plano de compra de moeda (JSON), opcional
  criado_por INTEGER,                       -- quem criou a meta
  criado_em TEXT NOT NULL DEFAULT (datetime('now')),
  secreta INTEGER NOT NULL DEFAULT 0,       -- sem uso: a meta secreta saiu do app (fica 0)
  ocasiao TEXT,                             -- data do casal que gerou a meta: 'aniv:<pessoa>:<ano>' ou 'namoro:<ano>'
  revelada_em TEXT                          -- sem uso: era o dia em que a meta secreta foi revelada
);

-- Checklist da viagem: tarefas com prazo opcional (o celular avisa 3 dias antes).
CREATE TABLE IF NOT EXISTS checklist (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  meta_id INTEGER NOT NULL,
  item TEXT NOT NULL,
  prazo TEXT,                               -- AAAA-MM-DD, opcional
  feito_em TEXT,                            -- quando foi marcado como feito
  feito_por INTEGER,
  criado_por INTEGER,
  criado_em TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX IF NOT EXISTS idx_checklist_meta ON checklist(meta_id);

-- Outros investimentos de cada pessoa (CDB, LCI/LCA, Tesouro Selic, prefixado, moeda guardada...).
-- Guarda só o que foi informado; o rendimento é calculado no celular com a Selic.
CREATE TABLE IF NOT EXISTS investimentos (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  pessoa_id INTEGER NOT NULL REFERENCES pessoas(id),
  nome TEXT NOT NULL,
  tipo TEXT NOT NULL CHECK (tipo IN ('selic', 'cdi', 'pre', 'moeda', 'manual')),
  taxa REAL,                                -- % do CDI (cdi) ou % ao ano (pre)
  isento INTEGER NOT NULL DEFAULT 0,        -- LCI/LCA: sem imposto de renda
  moeda TEXT,                               -- tipo 'moeda': USD, EUR...
  vencimento TEXT,                          -- AAAA-MM-DD, opcional
  meta_id INTEGER,                          -- conta para esta meta (opcional)
  criado_em TEXT NOT NULL DEFAULT (datetime('now'))
);

-- Aplicações, resgates e, no tipo 'manual', o valor atualizado informado pela pessoa.
CREATE TABLE IF NOT EXISTS inv_movimentos (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  investimento_id INTEGER NOT NULL REFERENCES investimentos(id),
  data TEXT NOT NULL,                       -- AAAA-MM-DD
  tipo TEXT NOT NULL CHECK (tipo IN ('aplicacao', 'resgate', 'valor')),
  valor_centavos INTEGER NOT NULL CHECK (valor_centavos >= 0),
  quantidade REAL,                          -- tipo 'moeda': unidades da moeda compradas ou vendidas
  criado_em TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX IF NOT EXISTS idx_invmov_inv ON inv_movimentos(investimento_id);

-- Compras já feitas para uma meta de viagem (passagens, hotel, moeda comprada...).
-- origem 'fundo': o dinheiro saiu do fundo e os saques ficam em movimentos (ids em JSON).
-- origem 'fora': pago no cartão ou por outra conta, por pago_por; pode ser parcelado.
CREATE TABLE IF NOT EXISTS compras (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  meta_id INTEGER NOT NULL,
  item TEXT NOT NULL,                       -- passagens | hospedagem | seguro | passeios | moeda | outro
  descricao TEXT NOT NULL,
  data TEXT NOT NULL,                       -- AAAA-MM-DD, quando comprou
  moeda TEXT NOT NULL DEFAULT 'BRL',        -- moeda do valor abaixo
  valor REAL NOT NULL,                      -- quanto foi, na moeda acima (na compra de moeda: quanto recebeu)
  valor_brl_centavos INTEGER NOT NULL,      -- quanto saiu em reais
  origem TEXT NOT NULL DEFAULT 'fora' CHECK (origem IN ('fundo', 'fora')),
  pago_por INTEGER,                         -- pessoa que pagou (origem 'fora')
  parcelas INTEGER NOT NULL DEFAULT 1,
  primeira_parcela TEXT,                    -- AAAA-MM
  cancelar_ate TEXT,                        -- AAAA-MM-DD, cancelamento grátis até
  movimentos TEXT,                          -- ids dos saques no fundo (JSON), origem 'fundo'
  criado_por INTEGER,
  criado_em TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX IF NOT EXISTS idx_compras_meta ON compras(meta_id);

-- O que foi apagado há pouco (aporte, saque ou compra), para o "Desfazer" do app.
-- O servidor guarda as linhas apagadas por 1 dia e as devolve iguais; a tarefa diária limpa o resto.
CREATE TABLE IF NOT EXISTS desfazer (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  pessoa_id INTEGER NOT NULL,               -- quem apagou (só essa pessoa pode desfazer)
  tipo TEXT NOT NULL,                       -- movimento | compra
  dados TEXT NOT NULL,                      -- as linhas apagadas (JSON)
  criado_em TEXT NOT NULL DEFAULT (datetime('now'))
);

-- Foto de capa de cada meta (o app manda reduzida). Guardada em base64; só sai para quem está logado.
CREATE TABLE IF NOT EXISTS fotos_meta (
  meta_id INTEGER PRIMARY KEY,
  tipo TEXT NOT NULL,                       -- image/jpeg | image/png | image/webp
  dados TEXT NOT NULL,                      -- a imagem em base64
  atualizado_em TEXT NOT NULL DEFAULT (datetime('now'))
);

-- Desafios do mês do casal (ex.: "um mês sem delivery"). O que economizaram pode virar aporte.
CREATE TABLE IF NOT EXISTS desafios (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  mes TEXT NOT NULL,                        -- AAAA-MM
  titulo TEXT NOT NULL,
  estimativa_centavos INTEGER,              -- quanto esperam economizar (opcional)
  status TEXT NOT NULL DEFAULT 'ativo' CHECK (status IN ('ativo', 'feito', 'nao_deu')),
  economia_centavos INTEGER,                -- quanto economizaram de verdade
  aporte_id INTEGER,                        -- aporte criado com a economia (opcional)
  criado_por INTEGER,
  criado_em TEXT NOT NULL DEFAULT (datetime('now')),
  concluido_em TEXT
);

-- Aporte programado: quem deixou a compra mensal programada no banco. No dia, o servidor registra o aporte
-- sozinho (origem 'programado', "a confirmar") até a pessoa conferir no banco ou importar o extrato.
CREATE TABLE IF NOT EXISTS programados (
  pessoa_id INTEGER PRIMARY KEY,
  valor_centavos INTEGER NOT NULL CHECK (valor_centavos > 0),
  dia INTEGER NOT NULL CHECK (dia BETWEEN 1 AND 28),
  desde TEXT NOT NULL,                      -- AAAA-MM-DD: não registra meses antes de ligar
  ultimo_mes TEXT,                          -- AAAA-MM do último mês já registrado (não registra de novo, nem se apagarem)
  criado_em TEXT NOT NULL DEFAULT (datetime('now'))
);

-- Cartela da viagem: casas com valores (centavos, JSON) que somam um extra. Cada aporte extra risca uma casa do mesmo valor.
CREATE TABLE IF NOT EXISTS cartelas (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  meta_id INTEGER,                          -- meta que a cartela ajuda (opcional)
  valores TEXT NOT NULL,
  criado_por INTEGER,
  criado_em TEXT NOT NULL DEFAULT (datetime('now')),
  tipo TEXT NOT NULL DEFAULT 'cartela'      -- 'cartela' ou 'semanas' (desafio das 52 semanas: a casa k é a semana k + 1)
);
-- Casa riscada e o aporte que a riscou: se o aporte for apagado, a casa fica livre de novo (e volta se ele for desfeito).
CREATE TABLE IF NOT EXISTS cartela_casas (
  cartela_id INTEGER NOT NULL,
  casa INTEGER NOT NULL,                    -- posição na cartela (0, 1, 2...)
  movimento_id INTEGER NOT NULL,
  pessoa_id INTEGER NOT NULL,
  marcado_em TEXT NOT NULL DEFAULT (datetime('now')),
  PRIMARY KEY (cartela_id, casa)
);

-- Lista de desejos do casal: o que cada um sonha fazer ou ter. Quando os dois curtem, pode virar meta.
CREATE TABLE IF NOT EXISTS desejos (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  titulo TEXT NOT NULL,
  preco_centavos INTEGER,                   -- opcional
  link TEXT,                                -- opcional (https)
  meta_id INTEGER,                          -- a meta em que virou (opcional)
  criado_por INTEGER NOT NULL,
  criado_em TEXT NOT NULL DEFAULT (datetime('now')),
  preco_em TEXT,                            -- AAAA-MM-DD em que o preço foi anotado ou conferido
  preco_anterior_centavos INTEGER,          -- o preço de antes da última mudança (ideia 141)
  preco_anterior_em TEXT                    -- AAAA-MM-DD desse preço de antes
);
CREATE TABLE IF NOT EXISTS desejo_curtidas (
  desejo_id INTEGER NOT NULL,
  pessoa_id INTEGER NOT NULL,
  PRIMARY KEY (desejo_id, pessoa_id)
);

-- Carinho num aporte da outra pessoa (um emoji por pessoa e aporte).
CREATE TABLE IF NOT EXISTS reacoes (
  movimento_id INTEGER NOT NULL,
  pessoa_id INTEGER NOT NULL,
  emoji TEXT NOT NULL,
  criado_em TEXT NOT NULL DEFAULT (datetime('now')),
  PRIMARY KEY (movimento_id, pessoa_id)
);

-- Avisos do celular ("Ela guardou dinheiro", "Ele mandou 💜"): um link secreto que só devolve quem, quando e o emoji,
-- nunca valores. O celular consulta algumas vezes por dia. Só o resumo (SHA-256) do segredo fica guardado.
CREATE TABLE IF NOT EXISTS avisos (
  pessoa_id INTEGER PRIMARY KEY,
  token_hash TEXT NOT NULL UNIQUE,
  criado_em TEXT NOT NULL DEFAULT (datetime('now'))
);

-- Cotações em reais (quanto vale 1 unidade da moeda), uma por dia, para a média histórica.
CREATE TABLE IF NOT EXISTS cotacoes (
  moeda TEXT NOT NULL,
  data TEXT NOT NULL,                       -- AAAA-MM-DD
  valor REAL NOT NULL,
  PRIMARY KEY (moeda, data)
);

-- Última cotação de cada moeda (renovada no máximo a cada minuto).
CREATE TABLE IF NOT EXISTS cotacao_atual (
  moeda TEXT PRIMARY KEY,
  valor REAL NOT NULL,
  variacao REAL,                            -- % no dia
  cotado_em TEXT,                           -- horário informado pela fonte
  buscado_em INTEGER NOT NULL               -- quando o servidor buscou (ms)
);

-- Selic diária (% ao dia), série 11 do Banco Central. Preenchida pela tarefa agendada.
-- O Banco Central recusa a Cloudflare: o servidor estima os dias novos com a Selic atual (BrasilAPI), sem fim de
-- semana nem feriado, e o selic_historico.ps1 (rodado pelo publicar.ps1) troca pelo número real.
CREATE TABLE IF NOT EXISTS selic (
  data TEXT PRIMARY KEY,                    -- AAAA-MM-DD (dia útil)
  taxa REAL NOT NULL,
  estimada INTEGER NOT NULL DEFAULT 0       -- 1 = estimada, ainda sem o número do Banco Central
);

-- IPCA mensal do IBGE (variação % no mês), para comparar o rendimento com a inflação.
-- O servidor busca todo dia (sai por volta do dia 10); o ipca_historico.ps1 é a reserva.
CREATE TABLE IF NOT EXISTS ipca (
  mes TEXT PRIMARY KEY,                     -- AAAA-MM
  variacao REAL NOT NULL                    -- % no mês (0.33 = 0,33%)
);

-- Regras do fundo do casal (chave/valor). 'divisao_metas': como o fundo se divide entre as metas (JSON do app).
CREATE TABLE IF NOT EXISTS config (
  chave TEXT PRIMARY KEY,
  valor TEXT NOT NULL
);
INSERT OR IGNORE INTO config (chave, valor) VALUES
  ('regra_divisao', 'livre'),
  ('regra_mes_sem_aporte', 'registra'),
  ('regra_saque', 'proporcional');

-- Convites: código de uso único, digitado uma vez no celular novo.
-- Só o resumo (SHA-256) fica guardado; o código em si nunca vai para o banco.
CREATE TABLE IF NOT EXISTS convites (
  codigo_hash TEXT PRIMARY KEY,
  pessoa_id INTEGER NOT NULL REFERENCES pessoas(id),
  expira_em TEXT NOT NULL,
  usado_em TEXT
);

-- Aparelhos conectados. Cada celular tem a sua sessão, que pode ser cancelada sozinha.
CREATE TABLE IF NOT EXISTS aparelhos (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  pessoa_id INTEGER NOT NULL REFERENCES pessoas(id),
  token_hash TEXT NOT NULL UNIQUE,
  nome TEXT,
  criado_em TEXT NOT NULL DEFAULT (datetime('now')),
  ultimo_uso TEXT NOT NULL DEFAULT (datetime('now')),
  revogado_em TEXT
);

-- Tentativas de convite erradas (para bloquear quem tenta adivinhar).
CREATE TABLE IF NOT EXISTS tentativas (
  ip TEXT NOT NULL,
  quando TEXT NOT NULL DEFAULT (datetime('now'))
);

-- Agenda de cada pessoa (Google Agenda e outras): um link secreto que a agenda assina, só com datas e nomes, sem valores.
-- Só o resumo (SHA-256) do segredo fica guardado; o link inteiro aparece só no celular que o criou.
CREATE TABLE IF NOT EXISTS agendas (
  pessoa_id INTEGER PRIMARY KEY,
  token_hash TEXT NOT NULL UNIQUE,
  criada_em TEXT NOT NULL DEFAULT (datetime('now')),
  buscada_em TEXT                           -- última vez que a agenda buscou (anotada no máximo uma vez por hora)
);

-- Registro de acessos (quem, quando, de qual aparelho).
CREATE TABLE IF NOT EXISTS acessos (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  pessoa_id INTEGER,
  email TEXT,
  evento TEXT NOT NULL,                     -- login | login_negado
  aparelho TEXT,
  quando TEXT NOT NULL DEFAULT (datetime('now'))
);
