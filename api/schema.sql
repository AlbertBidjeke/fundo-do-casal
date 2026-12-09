-- Banco de dados do Fundo do Casal (Cloudflare D1 / SQLite)
-- Valores em dinheiro sempre em centavos (inteiro), nunca em ponto flutuante.

CREATE TABLE IF NOT EXISTS pessoas (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  email TEXT NOT NULL UNIQUE,               -- identificador interno (ex.: "albert"), não precisa ser e-mail
  nome TEXT NOT NULL,
  foto TEXT,
  dia_lembrete INTEGER NOT NULL DEFAULT 5,
  lembrete_ativo INTEGER NOT NULL DEFAULT 1,
  valores_rapidos TEXT NOT NULL DEFAULT '[10000,15000,20000]',
  criado_em TEXT NOT NULL DEFAULT (datetime('now'))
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
  prazo TEXT NOT NULL,                      -- AAAA-MM
  corrigir_ipca INTEGER NOT NULL DEFAULT 0,
  moeda TEXT NOT NULL DEFAULT 'BRL',        -- moeda do valor da meta (BRL, USD, CLP...)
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
CREATE TABLE IF NOT EXISTS selic (
  data TEXT PRIMARY KEY,                    -- AAAA-MM-DD (dia útil)
  taxa REAL NOT NULL
);

-- Regras do fundo do casal (chave/valor).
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

-- Registro de acessos (quem, quando, de qual aparelho).
CREATE TABLE IF NOT EXISTS acessos (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  pessoa_id INTEGER,
  email TEXT,
  evento TEXT NOT NULL,                     -- login | login_negado
  aparelho TEXT,
  quando TEXT NOT NULL DEFAULT (datetime('now'))
);
