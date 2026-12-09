// API do Fundo do Casal (Cloudflare Worker + D1).
// Sem IA: só leitura/escrita no banco e a Selic diária do Banco Central.
//
// Login: cada celular entra uma vez com um código de convite de uso único (gerado pelo
// convite.ps1). Depois disso o aparelho guarda uma sessão própria, que pode ser cancelada.
//
// Variáveis:
//   DEV_LOGIN   "1" só no computador (arquivo .dev.vars), para testar sem convite

const SELIC_INICIO = '2026-05-01'; // o Tesouro Reserva foi lançado em 11/05/2026
const SESSAO_DIAS_SEM_USO = 180;   // sessão vence se o aparelho ficar 180 dias sem abrir o app
const TENTATIVAS_POR_HORA = 10;    // convites errados aceitos por hora, por endereço
const ATIVOS = ['TESOURO_RESERVA'];
// Moedas acompanhadas (cotação em reais). Fonte: AwesomeAPI, gratuita e sem chave.
const MOEDAS = ['USD', 'EUR', 'ARS', 'CLP', 'UYU', 'PYG', 'BOB', 'PEN', 'COP'];
const COTACAO_CACHE_MS = 60_000;

export default {
  async fetch(req, env, ctx) {
    if (req.method === 'OPTIONS') return new Response(null, { headers: cors() });
    try {
      return await rotear(req, env, ctx);
    } catch (e) {
      if (e instanceof Erro) return json({ erro: e.message }, e.status);
      console.error(e);
      return json({ erro: 'Erro interno' }, 500);
    }
  },
  async scheduled(_ev, env, ctx) {
    ctx.waitUntil(atualizarSelic(env));
    ctx.waitUntil(atualizarHistorico(env).then(() => atualizarCotacaoAtual(env)).catch((e) => console.error('cotações', e)));
  },
};

class Erro extends Error {
  constructor(status, message) { super(message); this.status = status; }
}

async function rotear(req, env, ctx) {
  const url = new URL(req.url);
  const p = url.pathname.replace(/\/+$/, '') || '/';
  const m = req.method;

  if (p === '/' && m === 'GET') return json({ ok: true, app: 'fundo-do-casal' });
  if (p === '/cotacoes' && m === 'GET') return cotacoes(env); // público: só cotações, nenhum dado de vocês
  if (p === '/auth/convite' && m === 'POST') return loginConvite(req, env);
  if (p === '/auth/dev' && m === 'POST') return loginDev(req, env);

  const eu = await autenticar(req, env);

  if (p === '/auth/sair' && m === 'POST') return sair(env, eu);
  if (p === '/dados' && m === 'GET') return dados(env, ctx, eu);
  if (p === '/me' && m === 'PUT') return atualizarMe(req, env, eu);
  if (p === '/movimentos' && m === 'POST') return criarMovimento(req, env, eu);
  let r = p.match(/^\/movimentos\/(\d+)$/);
  if (r && m === 'PUT') return editarMovimento(req, env, eu, +r[1]);
  if (r && m === 'DELETE') return apagarMovimento(env, eu, +r[1]);
  if (p === '/metas' && m === 'POST') return salvarMeta(req, env, eu, null);
  r = p.match(/^\/metas\/(\d+)$/);
  if (r && m === 'PUT') return salvarMeta(req, env, eu, +r[1]);
  if (r && m === 'DELETE') return apagarMeta(env, eu, +r[1]);
  if (p === '/acessos' && m === 'GET') return listarAcessos(env);
  throw new Erro(404, 'Rota não encontrada');
}

/* ------------------------------------------------------------------ login */

const nomeAparelho = (req) => (req.headers.get('X-Aparelho') || req.headers.get('User-Agent') || '').slice(0, 120);

async function sha256(texto) {
  const h = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(texto));
  return [...new Uint8Array(h)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

/** Código digitado → só letras e números maiúsculos ("abcd-2345" = "ABCD2345"). */
const normalizarCodigo = (c) => String(c || '').toUpperCase().replace(/[^A-Z0-9]/g, '');

async function loginConvite(req, env) {
  const ip = req.headers.get('CF-Connecting-IP') || 'local';
  const erradas = await env.DB.prepare("SELECT COUNT(*) AS n FROM tentativas WHERE ip = ? AND quando > datetime('now', '-1 hour')").bind(ip).first();
  if (erradas.n >= TENTATIVAS_POR_HORA) throw new Erro(429, 'Muitas tentativas. Espere uma hora e tente de novo.');

  const codigo = normalizarCodigo((await corpo(req)).codigo);
  const hash = codigo.length >= 8 ? await sha256(codigo) : '';
  // Marca como usado no mesmo comando que confere: um código nunca serve duas vezes.
  const conv = hash && await env.DB.prepare(
    "UPDATE convites SET usado_em = datetime('now') WHERE codigo_hash = ? AND usado_em IS NULL AND expira_em > datetime('now') RETURNING pessoa_id",
  ).bind(hash).first();
  if (!conv) {
    await env.DB.batch([
      env.DB.prepare('INSERT INTO tentativas (ip) VALUES (?)').bind(ip),
      env.DB.prepare("DELETE FROM tentativas WHERE quando < datetime('now', '-1 day')"),
      env.DB.prepare('INSERT INTO acessos (evento, aparelho) VALUES (?, ?)').bind('convite_errado', nomeAparelho(req)),
    ]);
    throw new Erro(403, 'Código inválido, já usado ou vencido. Peça um código novo.');
  }
  return abrirSessao(req, env, conv.pessoa_id);
}

async function loginDev(req, env) {
  if (env.DEV_LOGIN !== '1') throw new Erro(404, 'Rota não encontrada');
  const { email } = await corpo(req);
  const id = String(email || '').toLowerCase();
  await env.DB.prepare('INSERT INTO pessoas (email, nome) VALUES (?, ?) ON CONFLICT(email) DO NOTHING').bind(id, id.split('@')[0]).run();
  const p = await env.DB.prepare('SELECT id FROM pessoas WHERE email = ?').bind(id).first();
  return abrirSessao(req, env, p.id);
}

/** Cria a sessão deste aparelho: um segredo aleatório que só o celular conhece (o banco guarda o resumo). */
async function abrirSessao(req, env, pessoaId) {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  const token = btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  const aparelho = nomeAparelho(req);
  await env.DB.batch([
    env.DB.prepare('INSERT INTO aparelhos (pessoa_id, token_hash, nome) VALUES (?, ?, ?)').bind(pessoaId, await sha256(token), aparelho),
    env.DB.prepare('INSERT INTO acessos (pessoa_id, evento, aparelho) VALUES (?, ?, ?)').bind(pessoaId, 'login', aparelho),
  ]);
  const pessoa = await env.DB.prepare('SELECT * FROM pessoas WHERE id = ?').bind(pessoaId).first();
  return json({ token, pessoa: pessoaPublica(pessoa) });
}

async function autenticar(req, env) {
  const h = req.headers.get('Authorization') || '';
  const token = h.startsWith('Bearer ') ? h.slice(7) : '';
  if (token.length < 20) throw new Erro(401, 'Sessão expirada');
  const ap = await env.DB.prepare(
    `SELECT a.id AS aparelho_id, p.* FROM aparelhos a JOIN pessoas p ON p.id = a.pessoa_id
     WHERE a.token_hash = ? AND a.revogado_em IS NULL AND a.ultimo_uso > datetime('now', ?)`,
  ).bind(await sha256(token), `-${SESSAO_DIAS_SEM_USO} days`).first();
  if (!ap) throw new Erro(401, 'Sessão expirada');
  // anota o uso no máximo uma vez por hora (poucas gravações)
  await env.DB.prepare("UPDATE aparelhos SET ultimo_uso = datetime('now') WHERE id = ? AND ultimo_uso < datetime('now', '-1 hour')")
    .bind(ap.aparelho_id).run();
  return ap;
}

async function sair(env, eu) {
  await env.DB.prepare("UPDATE aparelhos SET revogado_em = datetime('now') WHERE id = ?").bind(eu.aparelho_id).run();
  return json({ ok: true });
}

const pessoaPublica = (p) => ({
  id: p.id, email: p.email, nome: p.nome, foto: p.foto,
  dia_lembrete: p.dia_lembrete, lembrete_ativo: !!p.lembrete_ativo,
  valores_rapidos: JSON.parse(p.valores_rapidos || '[]'),
});

/* ------------------------------------------------------------------ dados */

async function dados(env, ctx, eu) {
  const ultima = await env.DB.prepare('SELECT MAX(data) AS d FROM selic').first();
  if (!ultima?.d) await atualizarSelic(env);
  else if (diasEntre(ultima.d, hojeBR()) > 1) ctx.waitUntil(atualizarSelic(env));

  const temCotacao = await env.DB.prepare('SELECT COUNT(*) AS n FROM cotacao_atual').first();
  if (!temCotacao.n) await atualizarCotacaoAtual(env).catch((e) => console.error('cotações', e));

  const [pessoas, movimentos, metas, selic, config, cotacoesAtuais] = await Promise.all([
    env.DB.prepare('SELECT * FROM pessoas ORDER BY id').all(),
    env.DB.prepare('SELECT id, pessoa_id, ativo, data, tipo, valor_centavos, status, origem, obs FROM movimentos ORDER BY data, id').all(),
    env.DB.prepare('SELECT * FROM metas ORDER BY prazo, id').all(),
    env.DB.prepare('SELECT data, taxa FROM selic ORDER BY data').all(),
    env.DB.prepare('SELECT chave, valor FROM config').all(),
    env.DB.prepare('SELECT moeda, valor FROM cotacao_atual').all(),
  ]);
  return json({
    eu: pessoaPublica(eu),
    pessoas: pessoas.results.map(pessoaPublica),
    movimentos: movimentos.results,
    metas: metas.results.map((x) => ({ ...x, corrigir_ipca: !!x.corrigir_ipca })),
    selic: selic.results.map((s) => [s.data, s.taxa]),
    config: Object.fromEntries(config.results.map((c) => [c.chave, c.valor])),
    cotacoes: Object.fromEntries(cotacoesAtuais.results.map((c) => [c.moeda, c.valor])),
    hoje: hojeBR(),
  });
}

async function atualizarMe(req, env, eu) {
  const b = await corpo(req);
  const nome = b.nome === undefined ? eu.nome : texto(b.nome, 1, 40, 'nome');
  const dia = b.dia_lembrete === undefined ? eu.dia_lembrete : inteiro(b.dia_lembrete, 1, 28, 'dia do lembrete');
  const ativo = b.lembrete_ativo === undefined ? eu.lembrete_ativo : (b.lembrete_ativo ? 1 : 0);
  let valores = eu.valores_rapidos;
  if (b.valores_rapidos !== undefined) {
    if (!Array.isArray(b.valores_rapidos) || b.valores_rapidos.length < 1 || b.valores_rapidos.length > 4) throw new Erro(400, 'Informe de 1 a 4 valores rápidos');
    valores = JSON.stringify(b.valores_rapidos.map((v) => inteiro(v, 100, 100_000_00, 'valor rápido')));
  }
  await env.DB.prepare('UPDATE pessoas SET nome = ?, dia_lembrete = ?, lembrete_ativo = ?, valores_rapidos = ? WHERE id = ?')
    .bind(nome, dia, ativo, valores, eu.id).run();
  const p = await env.DB.prepare('SELECT * FROM pessoas WHERE id = ?').bind(eu.id).first();
  return json(pessoaPublica(p));
}

function lerMovimento(b) {
  const tipo = ['aporte', 'saque', 'pulo'].includes(b.tipo) ? b.tipo : null;
  if (!tipo) throw new Erro(400, 'Tipo inválido');
  const data = dataValida(b.data);
  if (data > hojeBR()) throw new Erro(400, 'A data não pode ser no futuro');
  const valor = tipo === 'pulo' ? 0 : inteiro(b.valor_centavos, 1, 100_000_000_00, 'valor');
  const ativo = ATIVOS.includes(b.ativo) ? b.ativo : 'TESOURO_RESERVA';
  const obs = b.obs ? texto(b.obs, 0, 200, 'observação') : null;
  const origem = ['lembrete', 'manual'].includes(b.origem) ? b.origem : 'manual';
  return { tipo, data, valor, ativo, obs, origem };
}

async function criarMovimento(req, env, eu) {
  const x = lerMovimento(await corpo(req));
  const r = await env.DB.prepare('INSERT INTO movimentos (pessoa_id, ativo, data, tipo, valor_centavos, origem, obs) VALUES (?, ?, ?, ?, ?, ?, ?) RETURNING id')
    .bind(eu.id, x.ativo, x.data, x.tipo, x.valor, x.origem, x.obs).first();
  return json({ id: r.id }, 201);
}

async function doDono(env, eu, id) {
  const mov = await env.DB.prepare('SELECT pessoa_id FROM movimentos WHERE id = ?').bind(id).first();
  if (!mov) throw new Erro(404, 'Movimento não encontrado');
  if (mov.pessoa_id !== eu.id) throw new Erro(403, 'Só quem registrou pode alterar este movimento');
}

async function editarMovimento(req, env, eu, id) {
  await doDono(env, eu, id);
  const x = lerMovimento(await corpo(req));
  // editado à mão: volta a ser estimado até a próxima conferência
  await env.DB.prepare("UPDATE movimentos SET ativo = ?, data = ?, tipo = ?, valor_centavos = ?, obs = ?, status = 'estimado', atualizado_em = datetime('now') WHERE id = ?")
    .bind(x.ativo, x.data, x.tipo, x.valor, x.obs, id).run();
  return json({ ok: true });
}

async function apagarMovimento(env, eu, id) {
  await doDono(env, eu, id);
  await env.DB.prepare('DELETE FROM movimentos WHERE id = ?').bind(id).run();
  return json({ ok: true });
}

async function salvarMeta(req, env, eu, id) {
  const b = await corpo(req);
  const nome = texto(b.nome, 1, 40, 'nome da meta');
  const icone = texto(b.icone || 'savings', 1, 30, 'ícone');
  const alvo = inteiro(b.alvo_centavos, 100, 100_000_000_00, 'valor da meta');
  const prazo = String(b.prazo || '');
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(prazo)) throw new Erro(400, 'Prazo inválido (use AAAA-MM)');
  const dono = b.dono === 'casal' || b.dono === undefined ? 'casal' : String(eu.id);
  const ipca = b.corrigir_ipca ? 1 : 0;
  const moeda = b.moeda === undefined || b.moeda === 'BRL' ? 'BRL' : MOEDAS.includes(b.moeda) ? b.moeda : null;
  if (!moeda) throw new Erro(400, 'Moeda inválida');
  if (id) {
    const atual = await env.DB.prepare('SELECT dono FROM metas WHERE id = ?').bind(id).first();
    if (!atual) throw new Erro(404, 'Meta não encontrada');
    if (atual.dono !== 'casal' && atual.dono !== String(eu.id)) throw new Erro(403, 'Meta de outra pessoa');
    await env.DB.prepare('UPDATE metas SET nome = ?, icone = ?, alvo_centavos = ?, prazo = ?, corrigir_ipca = ?, dono = ?, moeda = ? WHERE id = ?')
      .bind(nome, icone, alvo, prazo, ipca, dono, moeda, id).run();
    return json({ id });
  }
  const r = await env.DB.prepare('INSERT INTO metas (dono, nome, icone, alvo_centavos, prazo, corrigir_ipca, moeda) VALUES (?, ?, ?, ?, ?, ?, ?) RETURNING id')
    .bind(dono, nome, icone, alvo, prazo, ipca, moeda).first();
  return json({ id: r.id }, 201);
}

async function apagarMeta(env, eu, id) {
  const atual = await env.DB.prepare('SELECT dono FROM metas WHERE id = ?').bind(id).first();
  if (!atual) throw new Erro(404, 'Meta não encontrada');
  if (atual.dono !== 'casal' && atual.dono !== String(eu.id)) throw new Erro(403, 'Meta de outra pessoa');
  await env.DB.prepare('DELETE FROM metas WHERE id = ?').bind(id).run();
  return json({ ok: true });
}

async function listarAcessos(env) {
  const r = await env.DB.prepare(
    'SELECT p.nome, a.evento, a.aparelho, a.quando FROM acessos a LEFT JOIN pessoas p ON p.id = a.pessoa_id ORDER BY a.id DESC LIMIT 50',
  ).all();
  return json(r.results);
}

/* ------------------------------------------------------------------ Selic */

// Baixa a Selic diária (série 11, % ao dia) a partir do último dia salvo.
async function atualizarSelic(env) {
  const ultima = await env.DB.prepare('SELECT MAX(data) AS d FROM selic').first();
  const inicio = ultima?.d ? somarDias(ultima.d, 1) : SELIC_INICIO;
  const fim = hojeBR();
  if (inicio > fim) return 0;
  const br = (d) => `${d.slice(8, 10)}/${d.slice(5, 7)}/${d.slice(0, 4)}`;
  const url = `https://api.bcb.gov.br/dados/serie/bcdata.sgs.11/dados?formato=json&dataInicial=${br(inicio)}&dataFinal=${br(fim)}`;
  const r = await fetch(url, { headers: { Accept: 'application/json', 'User-Agent': 'fundo-do-casal/1.0' } });
  if (r.status === 404) return 0; // sem dias úteis novos no intervalo
  if (!r.ok) throw new Error('Banco Central respondeu ' + r.status);
  const lista = await r.json();
  if (!Array.isArray(lista) || !lista.length) return 0;
  const stmts = lista.map((x) => {
    const [d, mm, a] = String(x.data).split('/');
    return env.DB.prepare('INSERT OR REPLACE INTO selic (data, taxa) VALUES (?, ?)').bind(`${a}-${mm}-${d}`, parseFloat(x.valor));
  });
  await env.DB.batch(stmts);
  return stmts.length;
}

/* ------------------------------------------------------------------ moedas */

const AWESOME = 'https://economia.awesomeapi.com.br/json';
const dataDeTimestamp = (ts) => new Date(Number(ts) * 1000 - 3 * 3600e3).toISOString().slice(0, 10);

async function awesome(caminho) {
  const r = await fetch(`${AWESOME}/${caminho}`, { headers: { Accept: 'application/json', 'User-Agent': 'fundo-do-casal/1.0' } });
  if (!r.ok) throw new Error('AwesomeAPI respondeu ' + r.status);
  return r.json();
}

/** Última cotação de todas as moedas (uma chamada só). */
async function atualizarCotacaoAtual(env) {
  const j = await awesome('last/' + MOEDAS.map((m) => `${m}-BRL`).join(','));
  const agora = Date.now(), hoje = hojeBR();
  const stmts = [];
  for (const m of MOEDAS) {
    const x = j[`${m}BRL`];
    const valor = parseFloat(x?.bid);
    if (!(valor > 0)) continue;
    stmts.push(env.DB.prepare('INSERT OR REPLACE INTO cotacao_atual (moeda, valor, variacao, cotado_em, buscado_em) VALUES (?, ?, ?, ?, ?)')
      .bind(m, valor, parseFloat(x.pctChange) || 0, x.create_date || null, agora));
    stmts.push(env.DB.prepare('INSERT OR REPLACE INTO cotacoes (moeda, data, valor) VALUES (?, ?, ?)').bind(m, hoje, valor));
  }
  if (stmts.length) await env.DB.batch(stmts);
}

/** Histórico diário: um ano na primeira vez, depois só os últimos dias. */
async function atualizarHistorico(env) {
  const tem = await env.DB.prepare('SELECT moeda, COUNT(*) AS n FROM cotacoes GROUP BY moeda').all();
  const qtd = Object.fromEntries(tem.results.map((x) => [x.moeda, x.n]));
  for (const m of MOEDAS) {
    const dias = (qtd[m] || 0) < 200 ? 365 : 10;
    const lista = await awesome(`daily/${m}-BRL/${dias}`).catch(() => []);
    if (!Array.isArray(lista) || !lista.length) continue;
    const porDia = new Map();
    for (const x of lista) {
      const v = parseFloat(x.bid);
      if (v > 0 && x.timestamp) porDia.set(dataDeTimestamp(x.timestamp), v);
    }
    await env.DB.batch([...porDia].map(([d, v]) =>
      env.DB.prepare('INSERT OR REPLACE INTO cotacoes (moeda, data, valor) VALUES (?, ?, ?)').bind(m, d, v)));
  }
}

/** Cotações com médias de 90 dias e de 1 ano e os últimos 90 dias para o gráfico. */
async function cotacoes(env) {
  const ultima = await env.DB.prepare('SELECT MIN(buscado_em) AS t, COUNT(*) AS n FROM cotacao_atual').first();
  if (!ultima.n || Date.now() - ultima.t > COTACAO_CACHE_MS) {
    await atualizarCotacaoAtual(env).catch((e) => console.error('cotações', e)); // falhou: usa a última guardada
  }
  const hist = await env.DB.prepare("SELECT COUNT(*) AS n FROM cotacoes WHERE data < date('now', '-30 days')").first();
  if (hist.n < 100) await atualizarHistorico(env).catch((e) => console.error('histórico', e));

  const hoje = hojeBR(), d90 = somarDias(hoje, -90), d365 = somarDias(hoje, -365);
  const [atuais, stats, serie] = await Promise.all([
    env.DB.prepare('SELECT * FROM cotacao_atual').all(),
    env.DB.prepare(
      `SELECT moeda, AVG(CASE WHEN data >= ?1 THEN valor END) AS media90, AVG(valor) AS media365,
              MIN(valor) AS min365, MAX(valor) AS max365, COUNT(*) AS dias
       FROM cotacoes WHERE data >= ?2 GROUP BY moeda`,
    ).bind(d90, d365).all(),
    env.DB.prepare('SELECT moeda, data, valor FROM cotacoes WHERE data >= ? ORDER BY data').bind(d90).all(),
  ]);
  const st = Object.fromEntries(stats.results.map((x) => [x.moeda, x]));
  const series = {};
  for (const x of serie.results) (series[x.moeda] ||= []).push([x.data, x.valor]);
  const moedas = MOEDAS.map((m) => {
    const a = atuais.results.find((x) => x.moeda === m);
    if (!a) return null;
    const s = st[m] || {};
    return {
      codigo: m, valor: a.valor, variacao: a.variacao, cotado_em: a.cotado_em,
      media90: s.media90 ?? null, media365: s.media365 ?? null, min365: s.min365 ?? null, max365: s.max365 ?? null,
      dias: s.dias || 0, historico: series[m] || [],
    };
  }).filter(Boolean);
  return json({ atualizado_em: new Date(Math.max(0, ...atuais.results.map((x) => x.buscado_em))).toISOString(), moedas });
}

/* ------------------------------------------------------------------ util */

function hojeBR() {
  // data de hoje no fuso de Brasília (UTC-3, sem horário de verão)
  return new Date(Date.now() - 3 * 3600e3).toISOString().slice(0, 10);
}
function somarDias(d, n) {
  return new Date(Date.parse(d + 'T12:00:00Z') + n * 864e5).toISOString().slice(0, 10);
}
function diasEntre(a, b) {
  return Math.round((Date.parse(b + 'T12:00:00Z') - Date.parse(a + 'T12:00:00Z')) / 864e5);
}
function dataValida(v) {
  const s = String(v || '');
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s) || isNaN(Date.parse(s + 'T12:00:00Z')) || new Date(s + 'T12:00:00Z').toISOString().slice(0, 10) !== s) {
    throw new Erro(400, 'Data inválida');
  }
  return s;
}
function inteiro(v, min, max, nome) {
  const n = Number(v);
  if (!Number.isInteger(n) || n < min || n > max) throw new Erro(400, `Valor inválido: ${nome}`);
  return n;
}
function texto(v, min, max, nome) {
  const s = String(v ?? '').trim();
  if (s.length < min || s.length > max) throw new Erro(400, `Texto inválido: ${nome}`);
  return s;
}
async function corpo(req) {
  try {
    return await req.json();
  } catch {
    throw new Erro(400, 'JSON inválido');
  }
}
function cors() {
  return {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Authorization, Content-Type, X-Aparelho',
    'Access-Control-Max-Age': '86400',
  };
}
function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', ...cors() },
  });
}
