// API do Fundo do Casal (Cloudflare Worker + D1).
// Sem IA: só leitura/escrita no banco, a Selic diária do Banco Central e o IPCA mensal do IBGE.
//
// Login: cada celular entra uma vez com um código de convite de uso único (gerado pelo
// convite.ps1). Depois disso o aparelho guarda uma sessão própria, que pode ser cancelada.
//
// Variáveis:
//   DEV_LOGIN   "1" só no computador (arquivo .dev.vars), para testar sem convite

const SELIC_INICIO = '2026-01-01'; // o casal começou em 2026: Selic desde janeiro (retrospectiva e outros investimentos)
const INV_DESDE = '2026-01-01';    // aplicações que rendem Selic/CDI/taxa fixa: a conta usa a Selic desde esta data
const TIPOS_INV = ['selic', 'cdi', 'pre', 'moeda', 'manual'];
const TIPOS_MOV_INV = ['aplicacao', 'resgate', 'valor'];
const SESSAO_DIAS_SEM_USO = 180;   // sessão vence se o aparelho ficar 180 dias sem abrir o app
const TENTATIVAS_POR_HORA = 10;    // convites errados aceitos por hora, por endereço
const ATIVOS = ['TESOURO_RESERVA'];
// Moedas acompanhadas (cotação em reais). Fonte: AwesomeAPI, gratuita e sem chave.
const MOEDAS = ['USD', 'EUR', 'ARS', 'CLP', 'UYU', 'PYG', 'BOB', 'PEN', 'COP'];
const COTACAO_CACHE_MS = 60_000;
const SEM_PRAZO = '9999-12';       // meta sem prazo: o banco exige um prazo, e este fica depois de todos
const CORES = ['verde', 'rosa', 'azul', 'roxo', 'coral', 'dourado']; // cores que cada pessoa pode escolher no app
const EMOJIS = ['💜', '👏', '🎉', '🔥', '🥹'];                        // carinhos possíveis num aporte da outra pessoa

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
    ctx.waitUntil(registrarProgramados(env).catch((e) => console.error('programados', e)));
    ctx.waitUntil(atualizarIpca(env).catch((e) => console.error('ipca', e)));
    ctx.waitUntil(atualizarHistorico(env).then(() => atualizarCotacaoAtual(env)).catch((e) => console.error('cotações', e)));
    // o que foi apagado só pode ser desfeito por 1 dia
    ctx.waitUntil(env.DB.prepare("DELETE FROM desfazer WHERE criado_em < datetime('now', '-1 day')").run().catch((e) => console.error('desfazer', e)));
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
  // agenda (Google Agenda e outras): sem login, o segredo do link é a senha; só datas e nomes, nenhum valor
  const agenda = p.match(/^\/agenda\/([A-Za-z0-9_-]{43})\.ics$/);
  if (agenda && (m === 'GET' || m === 'HEAD')) return agendaIcs(env, agenda[1]);
  // avisos do celular: sem login, o segredo do link é a senha; só quem, quando e o emoji, nenhum valor
  const aviso = p.match(/^\/avisos\/([A-Za-z0-9_-]{43})$/);
  if (aviso && m === 'GET') return lerAvisos(env, aviso[1]);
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
  if (p === '/importar' && m === 'POST') return importar(req, env, eu);
  if (p === '/compras' && m === 'POST') return salvarCompra(req, env, eu, null);
  r = p.match(/^\/compras\/(\d+)$/);
  if (r && m === 'PUT') return salvarCompra(req, env, eu, +r[1]);
  if (r && m === 'DELETE') return apagarCompra(env, eu, +r[1]);
  r = p.match(/^\/desfazer\/(\d+)$/);
  if (r && m === 'POST') return desfazer(env, eu, +r[1]);
  r = p.match(/^\/metas\/(\d+)\/foto$/);
  if (r && m === 'GET') return lerFoto(env, eu, +r[1]);
  if (r && m === 'PUT') return salvarFoto(req, env, eu, +r[1]);
  if (r && m === 'DELETE') return apagarFoto(env, eu, +r[1]);
  if (p === '/desafios' && m === 'POST') return criarDesafio(req, env, eu);
  r = p.match(/^\/desafios\/(\d+)$/);
  if (r && m === 'PUT') return atualizarDesafio(req, env, eu, +r[1]);
  if (r && m === 'DELETE') return apagarDesafio(env, eu, +r[1]);
  r = p.match(/^\/metas\/(\d+)\/plano$/);
  if (r && m === 'PUT') return salvarPlano(req, env, eu, +r[1]);
  r = p.match(/^\/metas\/(\d+)\/pausa$/);
  if (r && m === 'PUT') return pausarMeta(req, env, eu, +r[1]);
  if (p === '/checklist' && m === 'POST') return salvarTarefa(req, env, eu, null);
  r = p.match(/^\/checklist\/(\d+)$/);
  if (r && m === 'PUT') return salvarTarefa(req, env, eu, +r[1]);
  if (r && m === 'DELETE') return apagarTarefa(env, eu, +r[1]);
  if (p === '/investimentos' && m === 'POST') return salvarInvestimento(req, env, eu, null);
  r = p.match(/^\/investimentos\/(\d+)$/);
  if (r && m === 'PUT') return salvarInvestimento(req, env, eu, +r[1]);
  if (r && m === 'DELETE') return apagarInvestimento(env, eu, +r[1]);
  r = p.match(/^\/investimentos\/(\d+)\/movimentos$/);
  if (r && m === 'POST') return salvarMovInv(req, env, eu, +r[1], null);
  r = p.match(/^\/inv-movimentos\/(\d+)$/);
  if (r && m === 'PUT') return salvarMovInv(req, env, eu, null, +r[1]);
  if (r && m === 'DELETE') return apagarMovInv(env, eu, +r[1]);
  if (p === '/acessos' && m === 'GET') return listarAcessos(env);
  if (p === '/config/divisao' && m === 'PUT') return salvarDivisao(req, env);
  if (p === '/programado' && m === 'PUT') return salvarProgramado(req, env, eu);
  if (p === '/programado' && m === 'DELETE') return apagarProgramado(env, eu);
  r = p.match(/^\/movimentos\/(\d+)\/confirmar$/);
  if (r && m === 'POST') return confirmarProgramado(env, eu, +r[1]);
  if (p === '/cartelas' && m === 'POST') return criarCartela(req, env, eu);
  r = p.match(/^\/cartelas\/(\d+)$/);
  if (r && m === 'DELETE') return apagarCartela(env, +r[1]);
  r = p.match(/^\/cartelas\/(\d+)\/casas\/(\d+)$/);
  if (r && m === 'POST') return riscarCasa(req, env, eu, +r[1], +r[2]);
  if (r && m === 'DELETE') return desmarcarCasa(env, +r[1], +r[2]);
  if (p === '/config/namoro' && m === 'PUT') return salvarNamoro(req, env);
  r = p.match(/^\/pessoas\/(\d+)\/apelido$/);
  if (r && m === 'PUT') return salvarApelido(req, env, eu, +r[1]);
  if (p === '/desejos' && m === 'POST') return salvarDesejo(req, env, eu, null);
  r = p.match(/^\/desejos\/(\d+)$/);
  if (r && m === 'PUT') return salvarDesejo(req, env, eu, +r[1]);
  if (r && m === 'DELETE') return apagarDesejo(env, +r[1]);
  r = p.match(/^\/desejos\/(\d+)\/curtir$/);
  if (r && m === 'POST') return curtirDesejo(env, eu, +r[1], true);
  if (r && m === 'DELETE') return curtirDesejo(env, eu, +r[1], false);
  r = p.match(/^\/movimentos\/(\d+)\/reacao$/);
  if (r && m === 'PUT') return reagir(req, env, eu, +r[1]);
  if (r && m === 'DELETE') return reagir(null, env, eu, +r[1]);
  if (p === '/avisos' && m === 'POST') return criarAvisos(env, eu);
  if (p === '/avisos' && m === 'DELETE') return apagarAvisos(env, eu);
  if (p === '/agenda' && m === 'GET') return verAgenda(env, eu);
  if (p === '/agenda' && m === 'POST') return criarAgenda(env, eu);
  if (p === '/agenda' && m === 'DELETE') return apagarAgenda(env, eu);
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

/** Um segredo aleatório de 32 bytes, em base64url (43 letras). */
function segredo() {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

/** Cria a sessão deste aparelho: um segredo aleatório que só o celular conhece (o banco guarda o resumo). */
async function abrirSessao(req, env, pessoaId) {
  const token = segredo();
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
  // quem sai do app deixa de receber os avisos no celular
  await env.DB.prepare('DELETE FROM avisos WHERE pessoa_id = ?').bind(eu.id).run().catch(() => {});
  return json({ ok: true });
}

const pessoaPublica = (p) => ({
  id: p.id, email: p.email, nome: p.nome, foto: p.foto,
  dia_lembrete: p.dia_lembrete, lembrete_ativo: !!p.lembrete_ativo,
  valores_rapidos: JSON.parse(p.valores_rapidos || '[]'),
  cor: p.cor ?? null, apelido: p.apelido ?? null, aniversario: p.aniversario ?? null,
});

/* ------------------------------------------------------------------ dados */

async function dados(env, ctx, eu) {
  // surpresa de aniversário que chegou ao dia: deixa de ser secreta antes de montar a resposta
  await revelarSurpresas(env).catch((e) => console.error('revelar', e));
  const ultima = await env.DB.prepare('SELECT MAX(data) AS d FROM selic').first();
  // A Selic nunca derruba a tela: se as fontes falharem, o app abre com a última taxa guardada.
  const selicFalhou = (e) => console.error('selic', e);
  if (!ultima?.d) await atualizarSelic(env).catch(selicFalhou);
  else if (diasEntre(ultima.d, hojeBR()) > 1) ctx.waitUntil(atualizarSelic(env).catch(selicFalhou));

  const temCotacao = await env.DB.prepare('SELECT COUNT(*) AS n FROM cotacao_atual').first();
  if (!temCotacao.n) await atualizarCotacaoAtual(env).catch((e) => console.error('cotações', e));

  // aporte programado do dia: já aparece "a confirmar" quando alguém abre o app
  await registrarProgramados(env).catch((e) => console.error('programados', e));

  // tabelas novas: sem elas ainda (servidor atualizado antes do banco), a tela abre sem esses dados
  const vazio = () => ({ results: [] });
  const [pessoas, movimentos, metas, selic, config, cotacoesAtuais, compras, quedas, checklist, investimentos, invMovs, ipca, fotos, desafios,
    programados, cartelas, casas, desejos, curtidas, reacoes] = await Promise.all([
    env.DB.prepare('SELECT * FROM pessoas ORDER BY id').all(),
    env.DB.prepare('SELECT id, pessoa_id, ativo, data, tipo, valor_centavos, status, origem, obs FROM movimentos ORDER BY data, id').all(),
    env.DB.prepare('SELECT * FROM metas ORDER BY prazo, id').all(),
    // Selic desde o primeiro registro (ou desde o começo do ano passado, para a retrospectiva)
    env.DB.prepare(`SELECT data, taxa FROM selic WHERE data >= (SELECT substr(MIN(d), 1, 4) || '-01-01' FROM (
        SELECT MIN(data) AS d FROM movimentos UNION ALL SELECT MIN(data) FROM inv_movimentos UNION ALL SELECT ?)) ORDER BY data`)
      .bind(`${+hojeBR().slice(0, 4) - 1}-01-01`).all(),
    env.DB.prepare('SELECT chave, valor FROM config').all(),
    env.DB.prepare('SELECT moeda, valor, buscado_em FROM cotacao_atual').all(),
    env.DB.prepare('SELECT * FROM compras ORDER BY data, id').all(),
    quedasAno(env),
    env.DB.prepare("SELECT * FROM checklist ORDER BY COALESCE(prazo, '9999-12-31'), id").all(),
    env.DB.prepare('SELECT * FROM investimentos ORDER BY id').all(),
    env.DB.prepare('SELECT * FROM inv_movimentos ORDER BY data, id').all(),
    // inflação desde 2026 (o casal começou em 2026); sem a tabela ainda, a tela abre sem ela
    env.DB.prepare("SELECT mes, variacao FROM ipca WHERE mes >= '2026-01' ORDER BY mes").all().catch(vazio),
    env.DB.prepare('SELECT meta_id, atualizado_em FROM fotos_meta').all().catch(vazio),
    env.DB.prepare('SELECT * FROM desafios ORDER BY mes, id').all().catch(vazio),
    env.DB.prepare('SELECT pessoa_id, valor_centavos, dia, desde, ultimo_mes FROM programados ORDER BY pessoa_id').all().catch(vazio),
    env.DB.prepare('SELECT * FROM cartelas ORDER BY id').all().catch(vazio),
    // casa riscada só vale enquanto o aporte que a riscou existir (apagou o aporte, a casa fica livre; desfez, volta)
    env.DB.prepare('SELECT c.* FROM cartela_casas c JOIN movimentos m ON m.id = c.movimento_id ORDER BY c.cartela_id, c.casa').all().catch(vazio),
    env.DB.prepare('SELECT * FROM desejos ORDER BY id').all().catch(vazio),
    env.DB.prepare('SELECT * FROM desejo_curtidas').all().catch(vazio),
    // carinho só vale enquanto o aporte existir
    env.DB.prepare('SELECT r.movimento_id, r.pessoa_id, r.emoji, r.criado_em FROM reacoes r JOIN movimentos m ON m.id = r.movimento_id ORDER BY r.criado_em').all().catch(vazio),
  ]);
  // meta secreta de outra pessoa: sai da lista (nem nome, nem valor, nem prazo); fica só o aviso de que existe
  const escondida = (g) => !!g.secreta && g.dono !== String(eu.id);
  const ocultas = new Set(metas.results.filter(escondida).map((g) => g.id));
  const visivel = (x) => !ocultas.has(x.meta_id);
  if (!ipca.results.length) ctx.waitUntil(atualizarIpca(env).catch((e) => console.error('ipca', e)));
  return json({
    eu: pessoaPublica(eu),
    pessoas: pessoas.results.map(pessoaPublica),
    movimentos: movimentos.results,
    metas: metas.results.filter((g) => !escondida(g)).map((x) => ({ ...x, corrigir_ipca: !!x.corrigir_ipca, secreta: !!x.secreta })),
    metas_secretas: metas.results.filter(escondida).map((g) => ({ id: g.id, dono: g.dono })),
    selic: selic.results.map((s) => [s.data, s.taxa]),
    config: Object.fromEntries(config.results.map((c) => [c.chave, c.valor])),
    cotacoes: Object.fromEntries(cotacoesAtuais.results.map((c) => [c.moeda, c.valor])),
    // quando o servidor buscou essas cotações (ms): o conversor do app diz de quando é a cotação guardada
    cotacoes_em: cotacoesAtuais.results.reduce((a, c) => Math.max(a, c.buscado_em || 0), 0) || null,
    compras: compras.results.filter(visivel).map((c) => ({ ...c, movimentos: undefined })),
    quedas_ano: quedas,
    checklist: checklist.results.filter(visivel),
    investimentos: investimentos.results.map((x) => ({ ...x, isento: !!x.isento, meta_id: visivel(x) ? x.meta_id : null })),
    inv_movimentos: invMovs.results,
    ipca: ipca.results.map((x) => [x.mes, x.variacao]),
    fotos: Object.fromEntries(fotos.results.filter(visivel).map((f) => [f.meta_id, f.atualizado_em])),
    desafios: desafios.results,
    programados: programados.results,
    cartelas: cartelas.results.filter(visivel).map((c) => ({ ...c, valores: JSON.parse(c.valores || '[]'), casas: casas.results.filter((x) => x.cartela_id === c.id) })),
    desejos: desejos.results.map((x) => ({
      ...x, meta_id: visivel(x) ? x.meta_id : null, curtidas: curtidas.results.filter((c) => c.desejo_id === x.id).map((c) => c.pessoa_id),
    })),
    reacoes: reacoes.results,
    hoje: hojeBR(),
  });
}

async function atualizarMe(req, env, eu) {
  const b = await corpo(req);
  const nome = b.nome === undefined ? eu.nome : texto(b.nome, 1, 40, 'nome');
  const dia = b.dia_lembrete === undefined ? eu.dia_lembrete : diaLembrete(b.dia_lembrete);
  const ativo = b.lembrete_ativo === undefined ? eu.lembrete_ativo : (b.lembrete_ativo ? 1 : 0);
  let valores = eu.valores_rapidos;
  if (b.valores_rapidos !== undefined) {
    if (!Array.isArray(b.valores_rapidos) || b.valores_rapidos.length < 1 || b.valores_rapidos.length > 4) throw new Erro(400, 'Informe de 1 a 4 valores rápidos');
    valores = JSON.stringify(b.valores_rapidos.map((v) => inteiro(v, 100, 100_000_00, 'valor rápido')));
  }
  let cor = eu.cor ?? null;
  if (b.cor !== undefined) {
    cor = b.cor === null ? null : CORES.includes(b.cor) ? b.cor : null;
    if (b.cor !== null && !cor) throw new Erro(400, 'Cor inválida');
    if (cor && await env.DB.prepare('SELECT 1 FROM pessoas WHERE cor = ? AND id != ?').bind(cor, eu.id).first()) {
      throw new Erro(409, 'Essa cor já é da outra pessoa');
    }
  }
  const aniversario = b.aniversario === undefined ? eu.aniversario ?? null : b.aniversario === null ? null : diaMes(b.aniversario);
  await env.DB.prepare('UPDATE pessoas SET nome = ?, dia_lembrete = ?, lembrete_ativo = ?, valores_rapidos = ?, cor = ?, aniversario = ? WHERE id = ?')
    .bind(nome, dia, ativo, valores, cor, aniversario, eu.id).run();
  const p = await env.DB.prepare('SELECT * FROM pessoas WHERE id = ?').bind(eu.id).first();
  return json(pessoaPublica(p));
}

/** "MM-DD" de um dia que existe (29/02 vale). */
/** Dia (AAAA-MM-DD) do aniversário [mmdd] no ano [ano]; 29/02 fora do ano bissexto cai em 01/03, como no app. */
function diaNoAno(ano, mmdd) {
  const bissexto = ano % 4 === 0 && (ano % 100 !== 0 || ano % 400 === 0);
  return `${ano}-${mmdd === '02-29' && !bissexto ? '03-01' : mmdd}`;
}

// Ideia 138: a meta secreta de aniversário se revela sozinha no dia (meia-noite de Brasília), e os dois veem a
// comemoração. Quem preparou não precisa lembrar de destravar.
async function revelarSurpresas(env) {
  const hoje = hojeBR();
  const metas = (await env.DB.prepare("SELECT id, ocasiao FROM metas WHERE secreta = 1 AND ocasiao LIKE 'aniv:%'").all()).results;
  if (!metas.length) return;
  const aniversarios = new Map((await env.DB.prepare('SELECT id, aniversario FROM pessoas').all()).results.map((p) => [p.id, p.aniversario]));
  const chegaram = metas.filter((g) => {
    const [, pessoa, ano] = g.ocasiao.split(':');
    const mmdd = aniversarios.get(Number(pessoa));
    return mmdd && diaNoAno(Number(ano), mmdd) <= hoje;
  });
  if (!chegaram.length) return;
  await env.DB.batch(chegaram.map((g) => env.DB.prepare('UPDATE metas SET secreta = 0, revelada_em = ? WHERE id = ? AND secreta = 1').bind(hoje, g.id)));
}

function diaMes(v) {
  const s = String(v || '');
  if (!/^\d{2}-\d{2}$/.test(s)) throw new Erro(400, 'Data inválida (use MM-DD)');
  const [m, d] = s.split('-').map(Number);
  if (m < 1 || m > 12 || d < 1 || d > new Date(Date.UTC(2024, m, 0)).getUTCDate()) throw new Erro(400, 'Data inválida (use MM-DD)');
  return s;
}

/** Apelido carinhoso: quem dá é a outra pessoa (o próprio nome se muda em /me). Vazio apaga. */
async function salvarApelido(req, env, eu, id) {
  if (id === eu.id) throw new Erro(403, 'O apelido é a outra pessoa que dá');
  if (!await env.DB.prepare('SELECT 1 FROM pessoas WHERE id = ?').bind(id).first()) throw new Erro(404, 'Pessoa não encontrada');
  const b = await corpo(req);
  const apelido = b.apelido == null || String(b.apelido).trim() === '' ? null : texto(b.apelido, 1, 24, 'apelido');
  await env.DB.prepare('UPDATE pessoas SET apelido = ? WHERE id = ?').bind(apelido, id).run();
  return json({ ok: true });
}

/** Começo do namoro (AAAA-MM-DD, no passado), ou null para apagar. */
async function salvarNamoro(req, env) {
  const b = await corpo(req);
  if (b.data == null) {
    await env.DB.prepare("DELETE FROM config WHERE chave = 'namoro'").run();
    return json({ ok: true });
  }
  const data = dataValida(b.data);
  if (data > hojeBR()) throw new Erro(400, 'A data não pode ser no futuro');
  await env.DB.prepare("INSERT INTO config (chave, valor) VALUES ('namoro', ?) ON CONFLICT(chave) DO UPDATE SET valor = excluded.valor").bind(data).run();
  return json({ ok: true });
}

/* ------------------------------------------------------------------ lista de desejos e carinhos */

async function salvarDesejo(req, env, eu, id) {
  const b = await corpo(req);
  const atual = id ? await env.DB.prepare('SELECT * FROM desejos WHERE id = ?').bind(id).first() : null;
  if (id && !atual) throw new Erro(404, 'Desejo não encontrado');
  const titulo = b.titulo === undefined && atual ? atual.titulo : texto(b.titulo, 1, 60, 'desejo');
  const preco = b.preco_centavos === undefined && atual ? atual.preco_centavos
    : b.preco_centavos == null ? null : inteiro(b.preco_centavos, 100, 100_000_000_00, 'preço');
  let link = b.link === undefined && atual ? atual.link : b.link == null || String(b.link).trim() === '' ? null : String(b.link).trim();
  if (link && (link.length > 300 || !/^https?:\/\/[^\s]+$/i.test(link))) throw new Erro(400, 'Link inválido (comece com https://)');
  let metaId = atual?.meta_id ?? null;
  if (b.meta_id !== undefined) {
    const meta = b.meta_id == null ? null : await metaPermitida(env, eu, inteiro(b.meta_id, 1, Number.MAX_SAFE_INTEGER, 'meta'));
    // a lista é dos dois: um desejo ligado a uma surpresa contaria a surpresa (e o outro celular o veria solto)
    if (meta?.secreta) throw new Erro(400, 'A lista de desejos é dos dois: ligue o desejo a uma meta que os dois veem');
    metaId = meta?.id ?? null;
  }
  // dia do preço: muda quando o preço muda ou quando alguém confere que continua o mesmo (ideia 140)
  const precoNovo = b.preco_centavos !== undefined && (!atual || preco !== atual.preco_centavos || b.preco_conferido === true);
  const precoEm = preco == null ? null : precoNovo ? hojeBR() : atual?.preco_em ?? null;
  if (id) {
    await env.DB.prepare('UPDATE desejos SET titulo = ?, preco_centavos = ?, link = ?, meta_id = ?, preco_em = ? WHERE id = ?')
      .bind(titulo, preco, link, metaId, precoEm, id).run();
    return json({ id });
  }
  const r = await env.DB.prepare('INSERT INTO desejos (titulo, preco_centavos, link, meta_id, criado_por, preco_em) VALUES (?, ?, ?, ?, ?, ?) RETURNING id')
    .bind(titulo, preco, link, metaId, eu.id, precoEm).first();
  // quem anota o desejo já curte
  await env.DB.prepare('INSERT OR IGNORE INTO desejo_curtidas (desejo_id, pessoa_id) VALUES (?, ?)').bind(r.id, eu.id).run();
  return json({ id: r.id }, 201);
}

async function apagarDesejo(env, id) {
  await env.DB.batch([
    env.DB.prepare('DELETE FROM desejo_curtidas WHERE desejo_id = ?').bind(id),
    env.DB.prepare('DELETE FROM desejos WHERE id = ?').bind(id),
  ]);
  return json({ ok: true });
}

async function curtirDesejo(env, eu, id, curtir) {
  if (!await env.DB.prepare('SELECT 1 FROM desejos WHERE id = ?').bind(id).first()) throw new Erro(404, 'Desejo não encontrado');
  await env.DB.prepare(curtir ? 'INSERT OR IGNORE INTO desejo_curtidas (desejo_id, pessoa_id) VALUES (?, ?)'
    : 'DELETE FROM desejo_curtidas WHERE desejo_id = ? AND pessoa_id = ?').bind(id, eu.id).run();
  return json({ ok: true });
}

/** Carinho num aporte da outra pessoa ([req] null: tira o carinho). */
async function reagir(req, env, eu, movId) {
  const mov = await env.DB.prepare('SELECT pessoa_id, tipo FROM movimentos WHERE id = ?').bind(movId).first();
  if (!mov) throw new Erro(404, 'Aporte não encontrado');
  if (mov.pessoa_id === eu.id || mov.tipo !== 'aporte') throw new Erro(403, 'Só dá para mandar carinho num aporte da outra pessoa');
  if (!req) {
    await env.DB.prepare('DELETE FROM reacoes WHERE movimento_id = ? AND pessoa_id = ?').bind(movId, eu.id).run();
    return json({ ok: true });
  }
  const emoji = (await corpo(req)).emoji;
  if (!EMOJIS.includes(emoji)) throw new Erro(400, 'Emoji inválido');
  await env.DB.prepare(
    `INSERT INTO reacoes (movimento_id, pessoa_id, emoji) VALUES (?, ?, ?)
     ON CONFLICT(movimento_id, pessoa_id) DO UPDATE SET emoji = excluded.emoji, criado_em = datetime('now')`,
  ).bind(movId, eu.id, emoji).run();
  return json({ ok: true });
}

/** Link dos avisos do celular (um por pessoa; criar de novo derruba o anterior). Só o celular guarda o segredo. */
async function criarAvisos(env, eu) {
  const token = segredo();
  await env.DB.prepare(
    `INSERT INTO avisos (pessoa_id, token_hash) VALUES (?, ?)
     ON CONFLICT(pessoa_id) DO UPDATE SET token_hash = excluded.token_hash, criado_em = datetime('now')`,
  ).bind(eu.id, await sha256(token)).run();
  return json({ caminho: `/avisos/${token}` }, 201);
}

async function apagarAvisos(env, eu) {
  await env.DB.prepare('DELETE FROM avisos WHERE pessoa_id = ?').bind(eu.id).run();
  return json({ ok: true });
}

/** O que o celular avisa (dos últimos 3 dias): aportes da outra pessoa e carinhos recebidos. Nenhum valor. */
async function lerAvisos(env, token) {
  const av = await env.DB.prepare('SELECT pessoa_id FROM avisos WHERE token_hash = ?').bind(await sha256(token)).first();
  if (!av) throw new Erro(404, 'Rota não encontrada');
  const eu = av.pessoa_id;
  const [pessoas, aportes, reacoes] = await Promise.all([
    env.DB.prepare('SELECT id, nome, apelido FROM pessoas WHERE id != ?').bind(eu).all(),
    env.DB.prepare(
      "SELECT id, pessoa_id, data FROM movimentos WHERE pessoa_id != ? AND tipo = 'aporte' AND criado_em > datetime('now', '-3 days') ORDER BY id",
    ).bind(eu).all(),
    env.DB.prepare(
      `SELECT r.movimento_id, r.pessoa_id, r.emoji FROM reacoes r JOIN movimentos m ON m.id = r.movimento_id
       WHERE m.pessoa_id = ? AND r.pessoa_id != ? AND r.criado_em > datetime('now', '-3 days') ORDER BY r.criado_em`,
    ).bind(eu, eu).all(),
  ]);
  return json({
    // o nome que esta pessoa vê: o apelido que ela deu, ou o nome
    pessoas: Object.fromEntries(pessoas.results.map((p) => [p.id, p.apelido || p.nome])),
    aportes: aportes.results,
    reacoes: reacoes.results,
  });
}

/** 1 a 28: dia fixo do mês; 101 a 105: 1º a 5º dia útil; 199: último dia útil. */
function diaLembrete(v) {
  const n = Number(v);
  if (Number.isInteger(n) && ((n >= 1 && n <= 28) || (n >= 101 && n <= 105) || n === 199)) return n;
  throw new Erro(400, 'Valor inválido: dia do lembrete');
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
  const mov = await env.DB.prepare('SELECT pessoa_id, origem FROM movimentos WHERE id = ?').bind(id).first();
  if (!mov) throw new Erro(404, 'Movimento não encontrado');
  if (mov.origem === 'compra') throw new Erro(409, 'Este saque é de uma compra da viagem: altere ou apague pela tela da viagem');
  if (mov.pessoa_id !== eu.id) throw new Erro(403, 'Só quem registrou pode alterar este movimento');
}

async function editarMovimento(req, env, eu, id) {
  await doDono(env, eu, id);
  const x = lerMovimento(await corpo(req));
  // editado à mão: volta a ser estimado até a próxima conferência
  // aporte programado editado à mão já foi conferido: deixa de ficar "a confirmar"
  await env.DB.prepare(`UPDATE movimentos SET ativo = ?, data = ?, tipo = ?, valor_centavos = ?, obs = ?, status = 'estimado',
      origem = CASE origem WHEN 'programado' THEN 'programado_ok' ELSE origem END, atualizado_em = datetime('now') WHERE id = ?`)
    .bind(x.ativo, x.data, x.tipo, x.valor, x.obs, id).run();
  return json({ ok: true });
}

async function apagarMovimento(env, eu, id) {
  await doDono(env, eu, id);
  const mov = await env.DB.prepare('SELECT * FROM movimentos WHERE id = ?').bind(id).first();
  const desfazer = await guardarApagado(env, eu, 'movimento', { movimentos: [mov] }, [env.DB.prepare('DELETE FROM movimentos WHERE id = ?').bind(id)]);
  return json({ ok: true, desfazer });
}

async function salvarMeta(req, env, eu, id) {
  const b = await corpo(req);
  const nome = texto(b.nome, 1, 40, 'nome da meta');
  const icone = texto(b.icone || 'savings', 1, 30, 'ícone');
  const alvo = inteiro(b.alvo_centavos, 100, 100_000_000_00, 'valor da meta');
  const prazo = String(b.prazo || '');
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(prazo)) throw new Erro(400, 'Prazo inválido (use AAAA-MM)');
  const dono = b.dono === 'casal' || b.dono === undefined ? 'casal' : String(eu.id);
  const moeda = b.moeda === undefined || b.moeda === 'BRL' ? 'BRL' : MOEDAS.includes(b.moeda) ? b.moeda : null;
  if (!moeda) throw new Erro(400, 'Moeda inválida');
  const orcamento = limparOrcamento(b.orcamento);
  const ida = b.ida ? dataValida(b.ida) : null;
  // meta secreta: só as pessoais (a do casal os dois veem); a data do casal que gerou a meta vem só ao criar
  const ocasiao = typeof b.ocasiao === 'string' && /^(aniv:\d+:\d{4}|namoro:\d{4})$/.test(b.ocasiao) ? b.ocasiao : null;
  // Correção pelo IPCA (só metas em reais): o valor vale em preços do mês ipca_desde e o app soma a inflação de
  // cada ano que acaba. O app manda o mês (o de antes, se o valor não mudou); app antigo, sem o campo, não muda a escolha.
  const mes = hojeBR().slice(0, 7);
  const desdeDoApp = typeof b.ipca_desde === 'string' && /^\d{4}-(0[1-9]|1[0-2])$/.test(b.ipca_desde) && b.ipca_desde <= mes ? b.ipca_desde : null;
  if (id) {
    const atual = await env.DB.prepare('SELECT dono, alvo_centavos, corrigir_ipca, ipca_desde, secreta, revelada_em FROM metas WHERE id = ?').bind(id).first();
    if (!atual) throw new Erro(404, 'Meta não encontrada');
    if (atual.dono !== 'casal' && atual.dono !== String(eu.id)) throw new Erro(403, 'Meta de outra pessoa');
    const ipca = moeda === 'BRL' && (b.corrigir_ipca === undefined ? !!atual.corrigir_ipca : !!b.corrigir_ipca) ? 1 : 0;
    const desde = !ipca ? null : desdeDoApp ?? (atual.corrigir_ipca && atual.alvo_centavos === alvo && atual.ipca_desde ? atual.ipca_desde : mes);
    const secreta = dono !== 'casal' && (b.secreta === undefined ? !!atual.secreta : !!b.secreta) ? 1 : 0;
    // meta do casal não some do outro celular: o que os dois guardaram e compraram para ela continua dos dois
    if (secreta && !atual.secreta && atual.dono === 'casal') throw new Erro(400, 'Uma meta do casal não pode virar secreta: crie uma meta só sua');
    if (secreta && !atual.secreta) {
      await env.DB.batch([
        env.DB.prepare("UPDATE movimentos SET obs = 'Compra' WHERE origem = 'compra' AND id IN (SELECT j.value FROM compras c, json_each(COALESCE(c.movimentos, '[]')) j WHERE c.meta_id = ?)").bind(id),
        env.DB.prepare('UPDATE desejos SET meta_id = NULL WHERE meta_id = ?').bind(id),
      ]);
    }
    // revelou agora: guarda o dia, para os dois verem a comemoração; voltou a ser secreta: some a revelação
    const revelada = secreta ? null : atual.secreta ? hojeBR() : atual.revelada_em ?? null;
    await env.DB.prepare('UPDATE metas SET nome = ?, icone = ?, alvo_centavos = ?, prazo = ?, corrigir_ipca = ?, ipca_desde = ?, dono = ?, moeda = ?, orcamento = ?, ida = ?, secreta = ?, revelada_em = ? WHERE id = ?')
      .bind(nome, icone, alvo, prazo, ipca, desde, dono, moeda, orcamento, ida, secreta, revelada, id).run();
    return json({ id });
  }
  const ipca = moeda === 'BRL' && b.corrigir_ipca ? 1 : 0;
  const secreta = dono !== 'casal' && b.secreta ? 1 : 0;
  const r = await env.DB.prepare('INSERT INTO metas (dono, nome, icone, alvo_centavos, prazo, corrigir_ipca, ipca_desde, moeda, orcamento, ida, criado_por, secreta, ocasiao) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id')
    .bind(dono, nome, icone, alvo, prazo, ipca, ipca ? desdeDoApp ?? mes : null, moeda, orcamento, ida, eu.id, secreta, ocasiao).first();
  return json({ id: r.id }, 201);
}

/** Pausa guardada na meta: { desde, ate, centavos } (ate = o mês em que a meta volta), ou null. */
function lerPausa(t) {
  try {
    const p = JSON.parse(t || 'null');
    return p && typeof p.desde === 'string' && typeof p.ate === 'string' ? p : null;
  } catch {
    return null;
  }
}

// Pausar: a meta fica com a parte do fundo que tem hoje (o app manda em centavos) até o mês em que volta, e sai do
// combinado e do ritmo. Retomar ({ ate: null }) guarda o período que já passou, para a divisão do fundo daqueles
// meses não mudar; pausa que começou neste mesmo mês some.
async function pausarMeta(req, env, eu, id) {
  const b = await corpo(req);
  const atual = await env.DB.prepare('SELECT dono, prazo, pausa FROM metas WHERE id = ?').bind(id).first();
  if (!atual) throw new Erro(404, 'Meta não encontrada');
  if (atual.dono !== 'casal' && atual.dono !== String(eu.id)) throw new Erro(403, 'Meta de outra pessoa');
  const mes = hojeBR().slice(0, 7);
  const antes = lerPausa(atual.pausa);
  const correndo = antes && antes.desde <= mes && mes < antes.ate;
  if (b.ate === null) {
    const pausa = !correndo ? atual.pausa : antes.desde < mes ? JSON.stringify({ ...antes, ate: mes }) : null;
    await env.DB.prepare('UPDATE metas SET pausa = ? WHERE id = ?').bind(pausa, id).run();
    return json({ ok: true });
  }
  const ate = String(b.ate || '');
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(ate) || ate <= mes || ate > somarMeses(mes, 24)) {
    throw new Erro(400, 'Volta inválida: escolha um mês de 1 a 24 meses à frente');
  }
  const centavos = inteiro(b.centavos ?? 0, 0, 100_000_000_00, 'parte do fundo');
  const adiar = inteiro(b.adiar_meses ?? 0, 0, 24, 'meses para adiar');
  // pausa que já corre: muda só a volta (o começo e a parte guardada continuam os de quando pausou)
  const pausa = correndo ? { desde: antes.desde, ate, centavos: antes.centavos } : { desde: mes, ate, centavos };
  const prazo = adiar && atual.prazo !== SEM_PRAZO ? somarMeses(atual.prazo, adiar) : atual.prazo;
  await env.DB.prepare('UPDATE metas SET pausa = ?, prazo = ? WHERE id = ?').bind(JSON.stringify(pausa), prazo, id).run();
  return json({ ok: true });
}

async function apagarMeta(env, eu, id) {
  const atual = await env.DB.prepare('SELECT dono FROM metas WHERE id = ?').bind(id).first();
  if (!atual) throw new Erro(404, 'Meta não encontrada');
  if (atual.dono !== 'casal' && atual.dono !== String(eu.id)) throw new Erro(403, 'Meta de outra pessoa');
  await env.DB.batch([
    env.DB.prepare('DELETE FROM compras WHERE meta_id = ?').bind(id),
    env.DB.prepare('DELETE FROM checklist WHERE meta_id = ?').bind(id),
    env.DB.prepare('DELETE FROM fotos_meta WHERE meta_id = ?').bind(id),
    // investimentos que contavam para a meta continuam existindo, só deixam de contar para ela
    env.DB.prepare('UPDATE investimentos SET meta_id = NULL WHERE meta_id = ?').bind(id),
    env.DB.prepare('DELETE FROM metas WHERE id = ?').bind(id),
  ]);
  await env.DB.prepare('UPDATE cartelas SET meta_id = NULL WHERE meta_id = ?').bind(id).run().catch(() => {});
  await env.DB.prepare('UPDATE desejos SET meta_id = NULL WHERE meta_id = ?').bind(id).run().catch(() => {});
  return json({ ok: true });
}

/* ------------------------------------------------------------------ importação de extratos */
// O app lê o arquivo no próprio celular e manda só data, tipo e valor de cada linha escolhida.
// Descrições, nomes, CPF e números de conta do extrato nunca saem do aparelho.

const FONTES = { banco: 'Importado do extrato do banco', b3: 'Importado da B3' };

async function importar(req, env, eu) {
  const b = await corpo(req);
  const obs = FONTES[b.fonte];
  if (!obs) throw new Erro(400, 'Fonte inválida');
  const novos = Array.isArray(b.novos) ? b.novos : [];
  const confirmar = Array.isArray(b.confirmar) ? b.confirmar : [];
  if (!novos.length && !confirmar.length) throw new Erro(400, 'Nada para importar');
  if (novos.length + confirmar.length > 500) throw new Erro(400, 'Muitas linhas de uma vez (máximo 500)');
  const hoje = hojeBR();
  const stmts = [];
  for (const x of novos) {
    const tipo = x.tipo === 'aporte' || x.tipo === 'saque' ? x.tipo : null;
    if (!tipo) throw new Erro(400, 'Tipo inválido');
    const data = dataValida(x.data);
    if (data > hoje) throw new Erro(400, 'Linha com data no futuro');
    const valor = inteiro(x.valor_centavos, 1, 100_000_000_00, 'valor');
    const ativo = ATIVOS.includes(x.ativo) ? x.ativo : 'TESOURO_RESERVA';
    stmts.push(env.DB.prepare("INSERT INTO movimentos (pessoa_id, ativo, data, tipo, valor_centavos, status, origem, obs) VALUES (?, ?, ?, ?, ?, 'confirmado', ?, ?)")
      .bind(eu.id, ativo, data, tipo, valor, b.fonte, obs));
  }
  // linhas que já tinham sido registradas à mão: ficam confirmadas, com a data e o valor do extrato
  for (const x of confirmar) {
    const id = inteiro(x.id, 1, Number.MAX_SAFE_INTEGER, 'movimento');
    const mov = await env.DB.prepare('SELECT pessoa_id, origem FROM movimentos WHERE id = ?').bind(id).first();
    if (!mov) throw new Erro(404, 'Movimento não encontrado');
    if (mov.pessoa_id !== eu.id || mov.origem === 'compra') throw new Erro(403, 'Só dá para confirmar os seus próprios aportes e saques');
    const data = dataValida(x.data);
    if (data > hoje) throw new Erro(400, 'Linha com data no futuro');
    const valor = inteiro(x.valor_centavos, 1, 100_000_000_00, 'valor');
    stmts.push(env.DB.prepare(`UPDATE movimentos SET data = ?, valor_centavos = ?, status = 'confirmado',
        origem = CASE origem WHEN 'programado' THEN 'programado_ok' ELSE origem END, atualizado_em = datetime('now') WHERE id = ?`)
      .bind(data, valor, id));
  }
  await env.DB.batch(stmts);
  return json({ novos: novos.length, confirmados: confirmar.length });
}

/* ------------------------------------------------------------------ compras da viagem */

const ITENS_COMPRA = ['passagens', 'hospedagem', 'seguro', 'passeios', 'moeda', 'outro'];

/** A meta precisa ser do casal ou de quem está mexendo. */
async function metaPermitida(env, eu, metaId) {
  const meta = await env.DB.prepare('SELECT id, dono, secreta FROM metas WHERE id = ?').bind(metaId).first();
  if (!meta) throw new Erro(404, 'Meta não encontrada');
  if (meta.dono !== 'casal' && meta.dono !== String(eu.id)) throw new Erro(403, 'Meta de outra pessoa');
  return meta;
}

async function salvarCompra(req, env, eu, id) {
  const b = await corpo(req);
  const metaId = inteiro(b.meta_id, 1, Number.MAX_SAFE_INTEGER, 'meta');
  const metaDaCompra = await metaPermitida(env, eu, metaId);
  const item = ITENS_COMPRA.includes(b.item) ? b.item : null;
  if (!item) throw new Erro(400, 'Item inválido');
  const descricao = texto(b.descricao, 1, 60, 'descrição');
  const data = dataValida(b.data);
  if (data > hojeBR()) throw new Erro(400, 'A data da compra não pode ser no futuro');
  const moeda = b.moeda === undefined || b.moeda === 'BRL' ? 'BRL' : MOEDAS.includes(b.moeda) ? b.moeda : null;
  if (!moeda) throw new Erro(400, 'Moeda inválida');
  const valor = Number(b.valor);
  if (!Number.isFinite(valor) || valor <= 0 || valor > 1e12) throw new Erro(400, 'Valor inválido');
  const brl = inteiro(b.valor_brl_centavos, 1, 100_000_000_00, 'valor em reais');
  const origem = b.origem === 'fundo' ? 'fundo' : 'fora';
  const pessoas = (await env.DB.prepare('SELECT id FROM pessoas').all()).results.map((x) => x.id);
  const pagoPor = origem === 'fora' ? (b.pago_por === undefined ? eu.id : inteiro(b.pago_por, 1, Number.MAX_SAFE_INTEGER, 'quem pagou')) : null;
  if (pagoPor !== null && !pessoas.includes(pagoPor)) throw new Erro(400, 'Quem pagou: pessoa inválida');
  const parcelas = origem === 'fundo' ? 1 : inteiro(b.parcelas ?? 1, 1, 48, 'parcelas');
  const primeira = parcelas > 1 ? String(b.primeira_parcela || '') : null;
  if (primeira !== null && !/^\d{4}-(0[1-9]|1[0-2])$/.test(primeira)) throw new Erro(400, 'Primeira parcela inválida (use AAAA-MM)');
  const cancelar = b.cancelar_ate ? dataValida(b.cancelar_ate) : null;

  // saques no fundo: quanto sai de cada pessoa (o app divide pela parte de cada um no fundo)
  let saques = [];
  if (origem === 'fundo') {
    if (!Array.isArray(b.saques) || !b.saques.length) throw new Erro(400, 'Informe de quem sai o dinheiro do fundo');
    saques = b.saques.map((s) => ({ pessoa: inteiro(s.pessoa_id, 1, Number.MAX_SAFE_INTEGER, 'pessoa'), valor: inteiro(s.valor_centavos, 0, brl, 'saque') }))
      .filter((s) => s.valor > 0);
    if (saques.some((s) => !pessoas.includes(s.pessoa))) throw new Erro(400, 'Saque de pessoa inválida');
    if (saques.reduce((a, s) => a + s.valor, 0) !== brl) throw new Erro(400, 'Os saques precisam somar o valor da compra');
  }
  // surpresa: sai só do dinheiro de quem a prepara, e o extrato da outra pessoa não pode contar o que é
  if (metaDaCompra.secreta && (saques.some((s) => String(s.pessoa) !== metaDaCompra.dono) || (pagoPor !== null && String(pagoPor) !== metaDaCompra.dono))) {
    throw new Erro(400, 'A compra de uma meta secreta sai só do seu dinheiro');
  }

  let anterior = null;
  if (id) {
    anterior = await env.DB.prepare('SELECT * FROM compras WHERE id = ?').bind(id).first();
    if (!anterior) throw new Erro(404, 'Compra não encontrada');
    await metaPermitida(env, eu, anterior.meta_id);
  }
  // Tudo num batch só (o D1 roda o batch como uma transação): apaga os saques da versão anterior, grava a compra
  // e cria os saques novos. Se qualquer passo falhar, nada muda: não sobra saque solto nem compra sem os seus saques.
  const campos = [metaId, item, descricao, data, moeda, valor, brl, origem, pagoPor, parcelas, primeira, cancelar];
  const stmts = JSON.parse(anterior?.movimentos || '[]').map((mid) => env.DB.prepare('DELETE FROM movimentos WHERE id = ?').bind(mid));
  const posCompra = stmts.length;
  stmts.push(id
    ? env.DB.prepare(
      'UPDATE compras SET meta_id = ?, item = ?, descricao = ?, data = ?, moeda = ?, valor = ?, valor_brl_centavos = ?, origem = ?, pago_por = ?, parcelas = ?, primeira_parcela = ?, cancelar_ate = ?, movimentos = NULL WHERE id = ?',
    ).bind(...campos, id)
    : env.DB.prepare(
      'INSERT INTO compras (meta_id, item, descricao, data, moeda, valor, valor_brl_centavos, origem, pago_por, parcelas, primeira_parcela, cancelar_ate, movimentos, criado_por) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, ?) RETURNING id',
    ).bind(...campos, eu.id));
  // cada saque entra na lista da compra logo depois de criado (last_insert_rowid = o saque recém-criado);
  // a compra nova é a de maior id, porque ninguém mais grava no meio da transação
  const obs = metaDaCompra.secreta ? 'Compra' : ('Compra da viagem: ' + descricao).slice(0, 200);
  const anotar = "UPDATE compras SET movimentos = json_insert(COALESCE(movimentos, '[]'), '$[#]', last_insert_rowid()) WHERE id = ";
  for (const s of saques) {
    stmts.push(env.DB.prepare("INSERT INTO movimentos (pessoa_id, ativo, data, tipo, valor_centavos, origem, obs) VALUES (?, 'TESOURO_RESERVA', ?, 'saque', ?, 'compra', ?)")
      .bind(s.pessoa, data, s.valor, obs));
    stmts.push(id ? env.DB.prepare(anotar + '?').bind(id) : env.DB.prepare(anotar + '(SELECT MAX(id) FROM compras)'));
  }
  const r = await env.DB.batch(stmts);
  if (id) return json({ id });
  return json({ id: r[posCompra].results[0].id }, 201);
}

async function apagarCompra(env, eu, id) {
  const c = await env.DB.prepare('SELECT * FROM compras WHERE id = ?').bind(id).first();
  if (!c) throw new Erro(404, 'Compra não encontrada');
  await metaPermitida(env, eu, c.meta_id);
  // a compra some e o dinheiro volta para o fundo (os saques dela são apagados)
  const ids = JSON.parse(c.movimentos || '[]');
  const movs = ids.length
    ? (await env.DB.prepare(`SELECT * FROM movimentos WHERE id IN (${ids.map(() => '?').join(', ')})`).bind(...ids).all()).results
    : [];
  const stmts = ids.map((mid) => env.DB.prepare('DELETE FROM movimentos WHERE id = ?').bind(mid));
  stmts.push(env.DB.prepare('DELETE FROM compras WHERE id = ?').bind(id));
  const desfazer = await guardarApagado(env, eu, 'compra', { compra: c, movimentos: movs }, stmts);
  return json({ ok: true, desfazer });
}

/* ------------------------------------------------------------------ desfazer */
// O que foi apagado fica guardado no servidor por 1 dia. O app mostra "Desfazer" por alguns segundos
// e pede de volta só pelo número: o servidor devolve exatamente o que apagou (mesmos ids e datas).

const COLUNAS = {
  movimentos: ['id', 'pessoa_id', 'ativo', 'data', 'tipo', 'valor_centavos', 'status', 'origem', 'obs', 'criado_em', 'atualizado_em'],
  compras: ['id', 'meta_id', 'item', 'descricao', 'data', 'moeda', 'valor', 'valor_brl_centavos', 'origem', 'pago_por', 'parcelas',
    'primeira_parcela', 'cancelar_ate', 'movimentos', 'criado_por', 'criado_em'],
};

async function guardarApagado(env, eu, tipo, dados, apagar) {
  const r = await env.DB.batch([
    env.DB.prepare('INSERT INTO desfazer (pessoa_id, tipo, dados) VALUES (?, ?, ?) RETURNING id').bind(eu.id, tipo, JSON.stringify(dados)),
    ...apagar,
  ]);
  return r[0].results[0].id;
}

function reinserir(env, tabela, linha) {
  const cols = COLUNAS[tabela].filter((c) => linha[c] !== undefined);
  return env.DB.prepare(`INSERT INTO ${tabela} (${cols.join(', ')}) VALUES (${cols.map(() => '?').join(', ')})`).bind(...cols.map((c) => linha[c]));
}

async function desfazer(env, eu, id) {
  const d = await env.DB.prepare("SELECT * FROM desfazer WHERE id = ? AND pessoa_id = ? AND criado_em >= datetime('now', '-1 day')").bind(id, eu.id).first();
  if (!d) throw new Erro(404, 'Não dá mais para desfazer');
  const x = JSON.parse(d.dados);
  if (x.compra) {
    const meta = await env.DB.prepare('SELECT id FROM metas WHERE id = ?').bind(x.compra.meta_id).first();
    if (!meta) throw new Erro(409, 'A meta desta compra não existe mais');
  }
  const stmts = (x.movimentos || []).filter(Boolean).map((m) => reinserir(env, 'movimentos', m));
  if (x.compra) stmts.push(reinserir(env, 'compras', x.compra));
  stmts.push(env.DB.prepare('DELETE FROM desfazer WHERE id = ?').bind(id));
  try {
    await env.DB.batch(stmts);
  } catch (e) {
    console.error('desfazer', e);
    throw new Erro(409, 'Não deu para desfazer');
  }
  return json({ ok: true });
}

/* ------------------------------------------------------------------ foto da meta */
// Foto de capa (o app já manda reduzida, ~200 KB). Fica no banco em base64 e só sai para quem está logado.

const FOTO_MAX = 1_200_000;

function tipoImagem(b) {
  if (b.length > 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return 'image/jpeg';
  if (b.length > 8 && b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) return 'image/png';
  if (b.length > 12 && String.fromCharCode(...b.subarray(0, 4)) === 'RIFF' && String.fromCharCode(...b.subarray(8, 12)) === 'WEBP') return 'image/webp';
  return null;
}

function paraBase64(b) {
  let s = '';
  for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000));
  return btoa(s);
}

function deBase64(t) {
  const s = atob(t);
  const b = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) b[i] = s.charCodeAt(i);
  return b;
}

async function lerFoto(env, eu, metaId) {
  // a foto de uma meta secreta só sai para quem a criou
  const meta = await env.DB.prepare('SELECT dono, secreta FROM metas WHERE id = ?').bind(metaId).first();
  if (meta?.secreta && meta.dono !== String(eu.id)) throw new Erro(404, 'Meta sem foto');
  const f = await env.DB.prepare('SELECT tipo, dados FROM fotos_meta WHERE meta_id = ?').bind(metaId).first();
  if (!f) throw new Erro(404, 'Meta sem foto');
  return new Response(deBase64(f.dados), { headers: { 'Content-Type': f.tipo, 'Cache-Control': 'private, no-store', ...cors() } });
}

async function salvarFoto(req, env, eu, metaId) {
  await metaPermitida(env, eu, metaId);
  const b = new Uint8Array(await req.arrayBuffer());
  if (!b.length) throw new Erro(400, 'Foto vazia');
  if (b.length > FOTO_MAX) throw new Erro(413, 'Foto grande demais (máximo 1,2 MB)');
  const tipo = tipoImagem(b);
  if (!tipo) throw new Erro(400, 'Formato de foto não aceito (use JPEG, PNG ou WebP)');
  const r = await env.DB.prepare(
    "INSERT INTO fotos_meta (meta_id, tipo, dados, atualizado_em) VALUES (?, ?, ?, datetime('now')) " +
      'ON CONFLICT(meta_id) DO UPDATE SET tipo = excluded.tipo, dados = excluded.dados, atualizado_em = excluded.atualizado_em RETURNING atualizado_em',
  ).bind(metaId, tipo, paraBase64(b)).first();
  return json({ ok: true, versao: r.atualizado_em });
}

async function apagarFoto(env, eu, metaId) {
  await metaPermitida(env, eu, metaId);
  await env.DB.prepare('DELETE FROM fotos_meta WHERE meta_id = ?').bind(metaId).run();
  return json({ ok: true });
}

/* ------------------------------------------------------------------ desafios do mês */
// Um desafio do casal por mês (ou mais), como "um mês sem delivery". Ao concluir, o que economizaram pode virar aporte.

function lerMes(v) {
  const s = String(v || '');
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(s)) throw new Erro(400, 'Mês inválido (use AAAA-MM)');
  return s;
}

async function criarDesafio(req, env, eu) {
  const b = await corpo(req);
  const titulo = texto(b.titulo, 2, 60, 'desafio');
  const hoje = hojeBR().slice(0, 7);
  const mes = b.mes === undefined ? hoje : lerMes(b.mes);
  if (mes < hoje) throw new Erro(400, 'O desafio precisa ser deste mês ou de um mês que vem');
  const estimativa = b.estimativa_centavos == null ? null : inteiro(b.estimativa_centavos, 0, 100_000_000_00, 'estimativa');
  const r = await env.DB.prepare('INSERT INTO desafios (mes, titulo, estimativa_centavos, criado_por) VALUES (?, ?, ?, ?) RETURNING id')
    .bind(mes, titulo, estimativa, eu.id).first();
  return json({ id: r.id }, 201);
}

async function atualizarDesafio(req, env, eu, id) {
  const atual = await env.DB.prepare('SELECT * FROM desafios WHERE id = ?').bind(id).first();
  if (!atual) throw new Erro(404, 'Desafio não encontrado');
  const b = await corpo(req);
  const status = b.status === undefined ? atual.status : ['ativo', 'feito', 'nao_deu'].includes(b.status) ? b.status : null;
  if (!status) throw new Erro(400, 'Situação inválida');
  const titulo = b.titulo === undefined ? atual.titulo : texto(b.titulo, 2, 60, 'desafio');
  const estimativa = b.estimativa_centavos === undefined ? atual.estimativa_centavos
    : b.estimativa_centavos === null ? null : inteiro(b.estimativa_centavos, 0, 100_000_000_00, 'estimativa');
  const economia = b.economia_centavos === undefined ? atual.economia_centavos
    : b.economia_centavos === null ? null : inteiro(b.economia_centavos, 0, 100_000_000_00, 'economia');
  // a economia vira aporte de quem concluiu (um só por desafio)
  let aporte = atual.aporte_id;
  if (b.aportar && status === 'feito' && !aporte) {
    if (!economia) throw new Erro(400, 'Informe quanto economizaram para virar aporte');
    const data = b.data === undefined ? hojeBR() : dataValida(b.data);
    if (data > hojeBR()) throw new Erro(400, 'A data não pode ser no futuro');
    const m = await env.DB.prepare("INSERT INTO movimentos (pessoa_id, ativo, data, tipo, valor_centavos, origem, obs) VALUES (?, 'TESOURO_RESERVA', ?, 'aporte', ?, 'manual', ?) RETURNING id")
      .bind(eu.id, data, economia, ('Desafio: ' + titulo).slice(0, 200)).first();
    aporte = m.id;
  }
  const concluido = status === 'ativo' ? null : atual.concluido_em || new Date().toISOString().slice(0, 19).replace('T', ' ');
  await env.DB.prepare('UPDATE desafios SET titulo = ?, estimativa_centavos = ?, status = ?, economia_centavos = ?, aporte_id = ?, concluido_em = ? WHERE id = ?')
    .bind(titulo, estimativa, status, economia, aporte, concluido, id).run();
  return json({ ok: true, aporte_id: aporte });
}

async function apagarDesafio(env, eu, id) {
  // o aporte que saiu do desafio continua: é dinheiro de verdade no fundo
  await env.DB.prepare('DELETE FROM desafios WHERE id = ?').bind(id).run();
  return json({ ok: true });
}

/* ------------------------------------------------------------------ plano de compra de moeda */
// Guardado na meta: { moeda, total, de: AAAA-MM, ate: AAAA-MM, dia }. As compras feitas entram como compras da viagem.

async function salvarPlano(req, env, eu, id) {
  await metaPermitida(env, eu, id);
  const plano = limparPlano((await corpo(req)).plano);
  await env.DB.prepare('UPDATE metas SET plano_moeda = ? WHERE id = ?').bind(plano, id).run();
  return json({ ok: true });
}

function limparPlano(p) {
  if (p === null || p === undefined) return null;
  if (typeof p !== 'object' || Array.isArray(p)) throw new Erro(400, 'Plano inválido');
  const moeda = MOEDAS.includes(p.moeda) ? p.moeda : null;
  if (!moeda) throw new Erro(400, 'Moeda do plano inválida');
  const total = numero(p.total, 0.01, 1e12, 'total do plano');
  const mes = /^\d{4}-(0[1-9]|1[0-2])$/;
  const de = String(p.de || ''), ate = String(p.ate || '');
  if (!mes.test(de) || !mes.test(ate) || ate < de) throw new Erro(400, 'Meses do plano inválidos');
  const meses = (+ate.slice(0, 4) - +de.slice(0, 4)) * 12 + (+ate.slice(5, 7) - +de.slice(5, 7)) + 1;
  if (meses > 36) throw new Erro(400, 'O plano pode ter no máximo 36 meses');
  const dia = inteiro(p.dia ?? 10, 1, 28, 'dia do lembrete');
  return JSON.stringify({ moeda, total, de, ate, dia });
}

/* ------------------------------------------------------------------ checklist da viagem */
// Qualquer um do casal marca e edita (meta do casal). Guarda quem marcou, para o "desde a última vez".

async function salvarTarefa(req, env, eu, id) {
  const b = await corpo(req);
  if (id) {
    const atual = await env.DB.prepare('SELECT * FROM checklist WHERE id = ?').bind(id).first();
    if (!atual) throw new Erro(404, 'Item não encontrado');
    await metaPermitida(env, eu, atual.meta_id);
    const item = b.item === undefined ? atual.item : texto(b.item, 1, 60, 'item');
    const prazo = b.prazo === undefined ? atual.prazo : b.prazo ? dataValida(b.prazo) : null;
    let feitoEm = atual.feito_em, feitoPor = atual.feito_por;
    if (b.feito === true && !atual.feito_em) {
      feitoEm = new Date().toISOString().slice(0, 19).replace('T', ' ');
      feitoPor = eu.id;
    } else if (b.feito === false) {
      feitoEm = null;
      feitoPor = null;
    }
    await env.DB.prepare('UPDATE checklist SET item = ?, prazo = ?, feito_em = ?, feito_por = ? WHERE id = ?')
      .bind(item, prazo, feitoEm, feitoPor, id).run();
    return json({ id });
  }
  const metaId = inteiro(b.meta_id, 1, Number.MAX_SAFE_INTEGER, 'meta');
  await metaPermitida(env, eu, metaId);
  const itens = Array.isArray(b.itens) ? b.itens : [{ item: b.item, prazo: b.prazo }];
  if (!itens.length || itens.length > 30) throw new Erro(400, 'Envie de 1 a 30 itens');
  const n = (await env.DB.prepare('SELECT COUNT(*) AS n FROM checklist WHERE meta_id = ?').bind(metaId).first()).n;
  if (n + itens.length > 100) throw new Erro(400, 'O checklist pode ter no máximo 100 itens');
  const stmts = itens.map((x) => env.DB.prepare('INSERT INTO checklist (meta_id, item, prazo, criado_por) VALUES (?, ?, ?, ?)')
    .bind(metaId, texto(x?.item, 1, 60, 'item'), x?.prazo ? dataValida(x.prazo) : null, eu.id));
  await env.DB.batch(stmts);
  return json({ ok: true, n: itens.length }, 201);
}

async function apagarTarefa(env, eu, id) {
  const atual = await env.DB.prepare('SELECT meta_id FROM checklist WHERE id = ?').bind(id).first();
  if (!atual) throw new Erro(404, 'Item não encontrado');
  await metaPermitida(env, eu, atual.meta_id);
  await env.DB.prepare('DELETE FROM checklist WHERE id = ?').bind(id).run();
  return json({ ok: true });
}

/* ------------------------------------------------------------------ outros investimentos */
// Cada investimento é de uma pessoa (no CPF dela); os dois veem, só o dono altera.
// O servidor guarda só nome, tipo, taxa e as aplicações/resgates; o rendimento é calculado no celular.

async function investimentoDoDono(env, eu, id) {
  const inv = await env.DB.prepare('SELECT * FROM investimentos WHERE id = ?').bind(id).first();
  if (!inv) throw new Erro(404, 'Investimento não encontrado');
  if (inv.pessoa_id !== eu.id) throw new Erro(403, 'Só quem cadastrou o investimento pode alterar');
  return inv;
}

function lerMovInv(tipoInv, b) {
  const tipo = TIPOS_MOV_INV.includes(b?.tipo) ? b.tipo : null;
  if (!tipo || (tipo === 'valor' && tipoInv !== 'manual')) throw new Erro(400, 'Tipo de registro inválido');
  const data = dataValida(b.data);
  if (data > hojeBR()) throw new Erro(400, 'A data não pode ser no futuro');
  if (['selic', 'cdi', 'pre'].includes(tipoInv) && data < INV_DESDE) {
    throw new Erro(400, 'Aplicações antes de 2026: registre o valor de hoje como uma aplicação de hoje');
  }
  const valor = inteiro(b.valor_centavos, tipo === 'valor' ? 0 : 1, 100_000_000_00, 'valor');
  const qtd = tipoInv === 'moeda' && tipo !== 'valor' ? numero(b.quantidade, 0.000001, 1e12, 'quantidade da moeda') : null;
  return { tipo, data, valor, qtd };
}

async function salvarInvestimento(req, env, eu, id) {
  const b = await corpo(req);
  const nome = texto(b.nome, 1, 40, 'nome do investimento');
  const tipo = TIPOS_INV.includes(b.tipo) ? b.tipo : null;
  if (!tipo) throw new Erro(400, 'Tipo de investimento inválido');
  const taxa = tipo === 'cdi' ? numero(b.taxa, 1, 300, '% do CDI') : tipo === 'pre' ? numero(b.taxa, 0.01, 100, 'taxa ao ano') : null;
  const isento = (tipo === 'cdi' || tipo === 'pre') && b.isento ? 1 : 0;
  const moeda = tipo === 'moeda' ? (MOEDAS.includes(b.moeda) ? b.moeda : null) : null;
  if (tipo === 'moeda' && !moeda) throw new Erro(400, 'Moeda inválida');
  const vencimento = b.vencimento && ['selic', 'cdi', 'pre'].includes(tipo) ? dataValida(b.vencimento) : null;
  const metaId = b.meta_id ? inteiro(b.meta_id, 1, Number.MAX_SAFE_INTEGER, 'meta') : null;
  if (metaId) await metaPermitida(env, eu, metaId);
  if (id) {
    const inv = await investimentoDoDono(env, eu, id);
    if (inv.tipo !== tipo) throw new Erro(400, 'O tipo não muda depois de criado: crie outro investimento');
    await env.DB.prepare('UPDATE investimentos SET nome = ?, taxa = ?, isento = ?, moeda = ?, vencimento = ?, meta_id = ? WHERE id = ?')
      .bind(nome, taxa, isento, moeda, vencimento, metaId, id).run();
    return json({ id });
  }
  const n = (await env.DB.prepare('SELECT COUNT(*) AS n FROM investimentos WHERE pessoa_id = ?').bind(eu.id).first()).n;
  if (n >= 50) throw new Erro(400, 'Máximo de 50 investimentos por pessoa');
  // a primeira aplicação vem junto, conferida antes de gravar qualquer coisa
  const primeira = b.primeira ? lerMovInv(tipo, { tipo: 'aplicacao', ...b.primeira }) : null;
  const r = await env.DB.prepare('INSERT INTO investimentos (pessoa_id, nome, tipo, taxa, isento, moeda, vencimento, meta_id) VALUES (?, ?, ?, ?, ?, ?, ?, ?) RETURNING id')
    .bind(eu.id, nome, tipo, taxa, isento, moeda, vencimento, metaId).first();
  if (primeira) {
    await env.DB.prepare('INSERT INTO inv_movimentos (investimento_id, data, tipo, valor_centavos, quantidade) VALUES (?, ?, ?, ?, ?)')
      .bind(r.id, primeira.data, primeira.tipo, primeira.valor, primeira.qtd).run();
  }
  return json({ id: r.id }, 201);
}

async function apagarInvestimento(env, eu, id) {
  await investimentoDoDono(env, eu, id);
  await env.DB.batch([
    env.DB.prepare('DELETE FROM inv_movimentos WHERE investimento_id = ?').bind(id),
    env.DB.prepare('DELETE FROM investimentos WHERE id = ?').bind(id),
  ]);
  return json({ ok: true });
}

async function salvarMovInv(req, env, eu, invId, id) {
  const b = await corpo(req);
  if (id) {
    const atual = await env.DB.prepare('SELECT investimento_id FROM inv_movimentos WHERE id = ?').bind(id).first();
    if (!atual) throw new Erro(404, 'Registro não encontrado');
    invId = atual.investimento_id;
  }
  const inv = await investimentoDoDono(env, eu, invId);
  const x = lerMovInv(inv.tipo, b);
  if (id) {
    await env.DB.prepare('UPDATE inv_movimentos SET data = ?, tipo = ?, valor_centavos = ?, quantidade = ? WHERE id = ?')
      .bind(x.data, x.tipo, x.valor, x.qtd, id).run();
    return json({ id });
  }
  const r = await env.DB.prepare('INSERT INTO inv_movimentos (investimento_id, data, tipo, valor_centavos, quantidade) VALUES (?, ?, ?, ?, ?) RETURNING id')
    .bind(inv.id, x.data, x.tipo, x.valor, x.qtd).first();
  return json({ id: r.id }, 201);
}

async function apagarMovInv(env, eu, id) {
  const atual = await env.DB.prepare('SELECT investimento_id FROM inv_movimentos WHERE id = ?').bind(id).first();
  if (!atual) throw new Erro(404, 'Registro não encontrado');
  await investimentoDoDono(env, eu, atual.investimento_id);
  await env.DB.prepare('DELETE FROM inv_movimentos WHERE id = ?').bind(id).run();
  return json({ ok: true });
}

async function listarAcessos(env) {
  const r = await env.DB.prepare(
    'SELECT p.nome, a.evento, a.aparelho, a.quando FROM acessos a LEFT JOIN pessoas p ON p.id = a.pessoa_id ORDER BY a.id DESC LIMIT 50',
  ).all();
  return json(r.results);
}

/* ------------------------------------------------------------------ Selic */

// Baixa a Selic diária (série 11, % ao dia) do Banco Central: os dias novos e os que ficaram estimados.
// Dia estimado (estimada = 1) é o que a fonte reserva preencheu; quando o número real chega, ele troca o estimado.
async function atualizarSelic(env) {
  const s = await env.DB.prepare('SELECT MAX(data) AS ultima, MIN(CASE WHEN estimada = 1 THEN data END) AS estimada FROM selic').first();
  const fim = hojeBR();
  const novos = s?.ultima ? somarDias(s.ultima, 1) : SELIC_INICIO; // primeiro dia ainda sem taxa
  const inicio = s?.estimada && s.estimada < novos ? s.estimada : novos; // os estimados voltam a ser pedidos
  if (inicio > fim) return 0;
  const br = (d) => `${d.slice(8, 10)}/${d.slice(5, 7)}/${d.slice(0, 4)}`;
  const url = `https://api.bcb.gov.br/dados/serie/bcdata.sgs.11/dados?formato=json&dataInicial=${br(inicio)}&dataFinal=${br(fim)}`;
  const r = await fetch(url, { headers: { Accept: 'application/json', 'User-Agent': 'fundo-do-casal/1.0' } }).catch(() => null);
  // 404: nenhum dia do intervalo publicado ainda. O Banco Central também costuma recusar a Cloudflare (403).
  // Nos dois casos, os dias que faltam ficam com a Selic atual da BrasilAPI, marcados como estimados.
  if (!r?.ok) return selicReserva(env, novos, fim, r ? r.status : 'sem resposta');
  const lista = await r.json().catch(() => null);
  const reais = (Array.isArray(lista) ? lista : []).map((x) => {
    const [d, mm, a] = String(x.data).split('/');
    return { data: `${a}-${mm}-${d}`, taxa: parseFloat(x.valor) };
  }).filter((x) => /^\d{4}-\d{2}-\d{2}$/.test(x.data) && x.taxa > 0 && x.taxa < 1);
  if (!reais.length) return selicReserva(env, novos, fim, 'resposta vazia');
  const ultimoReal = reais[reais.length - 1].data;
  const stmts = reais.map((x) => env.DB.prepare('INSERT OR REPLACE INTO selic (data, taxa, estimada) VALUES (?, ?, 0)').bind(x.data, x.taxa));
  // dia estimado que o Banco Central não tem é feriado: sai da conta
  stmts.push(env.DB.prepare('DELETE FROM selic WHERE estimada = 1 AND data >= ? AND data <= ?').bind(inicio, ultimoReal));
  await env.DB.batch(stmts);
  // depois do último dia publicado: estimados, até o número real sair
  const resto = ultimoReal < fim ? await selicReserva(env, somarDias(ultimoReal, 1), fim, 'ainda não publicado') : 0;
  return reais.length + resto;
}

/** Fonte reserva: a Selic atual (% ao ano) vira taxa diária, repetida nos dias úteis que faltam (sem fim de semana
 *  nem feriado), marcados como estimados até o número real chegar (selic_historico.ps1 ou a próxima busca).
 *  A Selic só muda nas reuniões do Copom, então repetir a taxa do dia é quase sempre exato. */
async function selicReserva(env, inicio, fim, motivo) {
  const dias = [];
  for (let d = inicio; d <= fim; d = somarDias(d, 1)) if (diaUtil(d)) dias.push(d);
  if (!dias.length) return 0; // só fim de semana ou feriado: não há o que estimar
  const ultima = await env.DB.prepare('SELECT taxa FROM selic ORDER BY data DESC LIMIT 1').first();
  let diaria = ultima?.taxa;
  try {
    const r = await fetch('https://brasilapi.com.br/api/taxas/v1/selic', { headers: { Accept: 'application/json' } });
    const anual = r.ok ? Number((await r.json())?.valor) : NaN;
    if (anual > 0 && anual < 100) diaria = Math.round((Math.pow(1 + anual / 100, 1 / 252) - 1) * 1e8) / 1e6;
  } catch { /* fica com a última taxa guardada */ }
  // sem nenhuma taxa e sem histórico, não inventa: o histórico precisa vir do Banco Central
  if (!diaria || !ultima) throw new Error(`Banco Central respondeu ${motivo} e não há histórico da Selic`);
  await env.DB.batch(dias.map((d) => env.DB.prepare('INSERT OR IGNORE INTO selic (data, taxa, estimada) VALUES (?, ?, 1)').bind(d, diaria)));
  return dias.length;
}

/** Domingo de Páscoa do ano (algoritmo de Meeus/Jones/Butcher), AAAA-MM-DD. */
function pascoa(ano) {
  const a = ano % 19, b = Math.floor(ano / 100), c = ano % 100, d = Math.floor(b / 4), e = b % 4;
  const f = Math.floor((b + 8) / 25), g = Math.floor((b - f + 1) / 3), h = (19 * a + b - d - g + 15) % 30;
  const i = Math.floor(c / 4), k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7;
  const m = Math.floor((a + 11 * h + 22 * l) / 451);
  const x = h + l - 7 * m + 114;
  return `${ano}-${String(Math.floor(x / 31)).padStart(2, '0')}-${String((x % 31) + 1).padStart(2, '0')}`;
}

const FERIADOS_FIXOS = ['01-01', '04-21', '05-01', '09-07', '10-12', '11-02', '11-15', '11-20', '12-25'];
const feriadosDoAno = new Map();

/** Feriados nacionais em que os bancos não abrem (calendário da ANBIMA): não têm Selic.
 *  Os de data fixa, Carnaval, Sexta-feira Santa e Corpus Christi. O app usa a mesma lista (business_days.dart). */
function feriados(ano) {
  let f = feriadosDoAno.get(ano);
  if (!f) {
    const p = pascoa(ano);
    f = new Set([...FERIADOS_FIXOS.map((md) => `${ano}-${md}`), somarDias(p, -48), somarDias(p, -47), somarDias(p, -2), somarDias(p, 60)]);
    feriadosDoAno.set(ano, f);
  }
  return f;
}

function diaUtil(d) {
  const dia = new Date(d + 'T12:00:00Z').getUTCDay();
  return dia !== 0 && dia !== 6 && !feriados(+d.slice(0, 4)).has(d);
}

/* ------------------------------------------------------------------ inflação */
// IPCA mensal do IBGE (tabela 1737, variável 63 = variação no mês, em %). Gratuito e sem chave.
// Sai por volta do dia 10 do mês seguinte. Se o IBGE recusar a Cloudflare, o ipca_historico.ps1 (publicar.ps1) preenche.
const IPCA_URL = 'https://servicodados.ibge.gov.br/api/v3/agregados/1737/periodos/-24/variaveis/63?localidades=N1%5Ball%5D';

async function atualizarIpca(env) {
  const ultimo = await env.DB.prepare('SELECT MAX(mes) AS m FROM ipca').first();
  const [a, m] = hojeBR().slice(0, 7).split('-').map(Number);
  const mesPassado = m === 1 ? `${a - 1}-12` : `${a}-${String(m - 1).padStart(2, '0')}`;
  if (ultimo?.m && ultimo.m >= mesPassado) return 0; // já tem o último publicado
  const r = await fetch(IPCA_URL, { headers: { Accept: 'application/json', 'User-Agent': 'fundo-do-casal/1.0' } });
  if (!r.ok) throw new Error(`IBGE respondeu ${r.status}`);
  const serie = (await r.json())?.[0]?.resultados?.[0]?.series?.[0]?.serie ?? {};
  const stmts = [];
  for (const [p, v] of Object.entries(serie)) {
    const x = parseFloat(v);
    if (!/^\d{6}$/.test(p) || !Number.isFinite(x) || Math.abs(x) > 50) continue; // "..." = mês ainda sem número
    stmts.push(env.DB.prepare('INSERT OR REPLACE INTO ipca (mes, variacao) VALUES (?, ?)').bind(`${p.slice(0, 4)}-${p.slice(4)}`, x));
  }
  if (stmts.length) await env.DB.batch(stmts);
  return stmts.length;
}

/** Orçamento da viagem (opcional): só números conhecidos, guardado como texto JSON. */
const CAMPOS_ORCAMENTO = ['noites', 'pessoas', 'hospedagem', 'comida', 'passeios', 'passagens_brl', 'margem'];
function limparOrcamento(o) {
  if (o === undefined || o === null) return null;
  if (typeof o !== 'object' || Array.isArray(o)) throw new Erro(400, 'Orçamento inválido');
  const limpo = {};
  for (const k of CAMPOS_ORCAMENTO) {
    const v = Number(o[k] ?? 0);
    if (!Number.isFinite(v) || v < 0 || v > 1e9) throw new Erro(400, 'Orçamento inválido');
    limpo[k] = v;
  }
  return JSON.stringify(limpo);
}

/* ------------------------------------------------------------------ moedas */
// Fonte principal: AwesomeAPI (quase tempo real). A Cloudflare divide endereços com muitos sites, então sem chave
// a AwesomeAPI costuma recusar (429). Com a chave gratuita (segredo AWESOME_KEY) funciona sempre.
// Reserva: currency-api no jsDelivr (gratuita, sem chave, uma cotação por dia).

const AWESOME = 'https://economia.awesomeapi.com.br/json';
const RESERVA = [
  'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@{d}/v1/currencies/brl.json',
  'https://{d}.currency-api.pages.dev/v1/currencies/brl.json',
];
const dataDeTimestamp = (ts) => new Date(Number(ts) * 1000 - 3 * 3600e3).toISOString().slice(0, 10);

async function awesome(env, caminho) {
  if (env.SO_RESERVA === '1') throw new Error('teste: só a reserva'); // usado só em testes locais
  const headers = { Accept: 'application/json', 'User-Agent': 'fundo-do-casal/1.0' };
  if (env.AWESOME_KEY) headers['x-api-key'] = env.AWESOME_KEY;
  const r = await fetch(`${AWESOME}/${caminho}`, { headers });
  if (!r.ok) throw new Error('AwesomeAPI respondeu ' + r.status);
  return r.json();
}

/** Reserva: {data, valores: {USD: 5.69, ...}} em reais por unidade; d = 'latest' ou AAAA-MM-DD. */
async function reserva(d) {
  for (const modelo of RESERVA) {
    try {
      const r = await fetch(modelo.replace('{d}', d), { headers: { Accept: 'application/json' } });
      if (!r.ok) continue;
      const j = await r.json();
      const valores = {};
      for (const m of MOEDAS) {
        const x = j.brl?.[m.toLowerCase()];
        if (x > 0) valores[m] = 1 / x;
      }
      return { data: j.date, valores };
    } catch { /* tenta o próximo endereço */ }
  }
  throw new Error('fonte reserva indisponível');
}

async function guardarAtuais(env, lista) {
  const agora = Date.now(), hoje = hojeBR();
  const stmts = [];
  for (const { moeda, valor, variacao, cotado_em } of lista) {
    stmts.push(env.DB.prepare('INSERT OR REPLACE INTO cotacao_atual (moeda, valor, variacao, cotado_em, buscado_em) VALUES (?, ?, ?, ?, ?)')
      .bind(moeda, valor, variacao, cotado_em, agora));
    stmts.push(env.DB.prepare('INSERT OR REPLACE INTO cotacoes (moeda, data, valor) VALUES (?, ?, ?)').bind(moeda, hoje, valor));
  }
  if (stmts.length) await env.DB.batch(stmts);
}

/** Última cotação de todas as moedas: AwesomeAPI e, se recusar, a reserva. */
async function atualizarCotacaoAtual(env) {
  try {
    const j = await awesome(env, 'last/' + MOEDAS.map((m) => `${m}-BRL`).join(','));
    const lista = [];
    for (const m of MOEDAS) {
      const x = j[`${m}BRL`], valor = parseFloat(x?.bid);
      if (valor > 0) lista.push({ moeda: m, valor, variacao: parseFloat(x.pctChange) || 0, cotado_em: x.create_date || null });
    }
    if (lista.length) return guardarAtuais(env, lista);
  } catch (e) {
    console.log('AwesomeAPI indisponível, usando a reserva:', e.message);
  }
  const { data, valores } = await reserva('latest');
  // variação: comparada com o dia anterior guardado
  const ant = await env.DB.prepare('SELECT moeda, valor FROM cotacoes WHERE data = (SELECT MAX(data) FROM cotacoes WHERE data < ?)').bind(hojeBR()).all();
  const antes = Object.fromEntries(ant.results.map((x) => [x.moeda, x.valor]));
  await guardarAtuais(env, Object.entries(valores).map(([moeda, valor]) => ({
    moeda, valor, cotado_em: data, variacao: antes[moeda] ? (valor / antes[moeda] - 1) * 100 : 0,
  })));
}

/** Histórico diário. Um ano na primeira vez, depois só os últimos dias. No máximo uma tentativa por hora. */
async function atualizarHistorico(env, { forcar = false } = {}) {
  const ult = await env.DB.prepare("SELECT valor FROM config WHERE chave = 'cotacoes_tentativa'").first();
  if (!forcar && ult && Date.now() - Number(ult.valor) < 3600e3) return;
  await env.DB.prepare("INSERT OR REPLACE INTO config (chave, valor) VALUES ('cotacoes_tentativa', ?)").bind(String(Date.now())).run();

  const hoje = hojeBR();
  const tem = await env.DB.prepare('SELECT moeda, MIN(data) AS desde FROM cotacoes GROUP BY moeda').all();
  const desde = Object.fromEntries(tem.results.map((x) => [x.moeda, x.desde]));
  const completo = (m) => desde[m] && desde[m] <= somarDias(hoje, -300);
  const faltou = [];
  for (const m of MOEDAS) {
    try {
      const lista = await awesome(env, `daily/${m}-BRL/${completo(m) ? 10 : 360}`);
      if (!Array.isArray(lista) || !lista.length) throw new Error('vazio');
      const porDia = new Map();
      for (const x of lista) {
        const v = parseFloat(x.bid);
        if (v > 0 && x.timestamp) porDia.set(dataDeTimestamp(x.timestamp), v);
      }
      await env.DB.batch([...porDia].map(([d, v]) =>
        env.DB.prepare('INSERT OR REPLACE INTO cotacoes (moeda, data, valor) VALUES (?, ?, ?)').bind(m, d, v)));
    } catch {
      if (!completo(m)) faltou.push(m);
    }
  }
  if (!faltou.length) return;
  // Reserva: um arquivo por data com todas as moedas; uma amostra a cada 14 dias cobre o ano (a média é feita por mês).
  const stmts = [];
  for (let n = 14; n <= 364; n += 14) {
    const d = somarDias(hoje, -n);
    try {
      const { valores } = await reserva(d);
      for (const m of faltou) if (valores[m]) stmts.push(env.DB.prepare('INSERT OR IGNORE INTO cotacoes (moeda, data, valor) VALUES (?, ?, ?)').bind(m, d, valores[m]));
    } catch { /* pula a data */ }
  }
  if (stmts.length) await env.DB.batch(stmts);
}

/** Quanto cada moeda ganhou (+) ou perdeu (−) contra o dólar em cerca de 1 ano (0,25 = 25%).
 *  Moeda de inflação alta aparece aqui como uma queda forte: o app passa a planejar a viagem em dólar. */
async function quedasAno(env) {
  const hoje = hojeBR();
  const [atuais, antigas] = await Promise.all([
    env.DB.prepare('SELECT moeda, valor FROM cotacao_atual').all(),
    env.DB.prepare(
      `SELECT c.moeda, c.valor FROM cotacoes c
       WHERE c.data = (SELECT MIN(data) FROM cotacoes WHERE moeda = c.moeda AND data >= ?1) AND c.data <= ?2`,
    ).bind(somarDias(hoje, -365), somarDias(hoje, -300)).all(),
  ]);
  const agora = Object.fromEntries(atuais.results.map((x) => [x.moeda, x.valor]));
  const antes = Object.fromEntries(antigas.results.map((x) => [x.moeda, x.valor]));
  if (!agora.USD || !antes.USD) return {};
  const out = {};
  for (const m of MOEDAS) {
    if (m === 'USD' || !agora[m] || !antes[m]) continue;
    out[m] = Math.round(((agora[m] / agora.USD) / (antes[m] / antes.USD) - 1) * 1000) / 1000;
  }
  return out;
}

/** Cotações com médias e os últimos 90 dias para o gráfico. A média de 1 ano é a média das médias de cada mês,
 *  para dar o mesmo peso a todos os meses mesmo quando há mais cotações guardadas nos meses recentes. */
async function cotacoes(env) {
  const ultima = await env.DB.prepare('SELECT MIN(buscado_em) AS t, COUNT(*) AS n FROM cotacao_atual').first();
  if (!ultima.n || Date.now() - ultima.t > COTACAO_CACHE_MS) {
    await atualizarCotacaoAtual(env).catch((e) => console.error('cotações', e)); // falhou: usa a última guardada
  }
  const hoje = hojeBR(), d90 = somarDias(hoje, -90), d365 = somarDias(hoje, -365);
  const antigo = await env.DB.prepare('SELECT MIN(data) AS desde FROM cotacoes').first();
  if (!antigo.desde || antigo.desde > somarDias(hoje, -300)) await atualizarHistorico(env).catch((e) => console.error('histórico', e));

  const [atuais, stats, meses, serie] = await Promise.all([
    env.DB.prepare('SELECT * FROM cotacao_atual').all(),
    env.DB.prepare(
      `SELECT moeda, AVG(CASE WHEN data >= ?1 THEN valor END) AS media90, MIN(valor) AS min365, MAX(valor) AS max365, COUNT(*) AS dias
       FROM cotacoes WHERE data >= ?2 GROUP BY moeda`,
    ).bind(d90, d365).all(),
    env.DB.prepare(
      `SELECT moeda, AVG(media) AS media365 FROM
         (SELECT moeda, substr(data, 1, 7) AS mes, AVG(valor) AS media FROM cotacoes WHERE data >= ? GROUP BY moeda, mes)
       GROUP BY moeda`,
    ).bind(d365).all(),
    env.DB.prepare('SELECT moeda, data, valor FROM cotacoes WHERE data >= ? ORDER BY data').bind(d90).all(),
  ]);
  const quedas = await quedasAno(env);
  const st = Object.fromEntries(stats.results.map((x) => [x.moeda, x]));
  const med = Object.fromEntries(meses.results.map((x) => [x.moeda, x.media365]));
  const series = {};
  for (const x of serie.results) (series[x.moeda] ||= []).push([x.data, x.valor]);
  const moedas = MOEDAS.map((m) => {
    const a = atuais.results.find((x) => x.moeda === m);
    if (!a) return null;
    const s = st[m] || {};
    return {
      codigo: m, valor: a.valor, variacao: a.variacao, cotado_em: a.cotado_em,
      media90: s.media90 ?? null, media365: med[m] ?? null, min365: s.min365 ?? null, max365: s.max365 ?? null,
      dias: s.dias || 0, historico: series[m] || [], queda_ano: quedas[m] ?? null,
    };
  }).filter(Boolean);
  return json({ atualizado_em: new Date(Math.max(0, ...atuais.results.map((x) => x.buscado_em))).toISOString(), moedas });
}

/* ------------------------------------------------------------------ divisão do fundo entre as metas */
// Por ordem (a primeira meta enche antes da próxima) ou por porcentagem do fundo. A conta é feita no app.

async function salvarDivisao(req, env) {
  const b = await corpo(req);
  const modo = ['ordem', 'porcentagem'].includes(b.modo) ? b.modo : null;
  if (!modo) throw new Erro(400, 'Modo inválido');
  const ordem = Array.isArray(b.ordem) ? b.ordem.slice(0, 100).map((x) => inteiro(x, 1, Number.MAX_SAFE_INTEGER, 'meta')) : [];
  const pct = {};
  if (b.pct && typeof b.pct === 'object' && !Array.isArray(b.pct)) {
    for (const [k, v] of Object.entries(b.pct).slice(0, 100)) pct[inteiro(k, 1, Number.MAX_SAFE_INTEGER, 'meta')] = numero(v, 0, 100, 'porcentagem');
  }
  if (Object.values(pct).reduce((a, x) => a + x, 0) > 100.001) throw new Erro(400, 'As porcentagens passam de 100%');
  const valor = JSON.stringify({ modo, ordem, pct });
  await env.DB.prepare('INSERT INTO config (chave, valor) VALUES (?, ?) ON CONFLICT(chave) DO UPDATE SET valor = excluded.valor')
    .bind('divisao_metas', valor).run();
  return json({ ok: true });
}

/* ------------------------------------------------------------------ aporte programado */
// Quem deixou a compra mensal programada no banco: no dia, o servidor registra o aporte sozinho,
// "a confirmar". Um toque confirma (ou apaga, se não saiu); importar o extrato da B3 também confirma.

async function salvarProgramado(req, env, eu) {
  const b = await corpo(req);
  const valor = inteiro(b.valor_centavos, 100, 100_000_00, 'valor');
  const dia = inteiro(b.dia, 1, 28, 'dia');
  // ligar agora não registra meses passados; mudar o valor ou o dia não registra o mesmo mês de novo
  await env.DB.prepare(`INSERT INTO programados (pessoa_id, valor_centavos, dia, desde) VALUES (?, ?, ?, ?)
      ON CONFLICT(pessoa_id) DO UPDATE SET valor_centavos = excluded.valor_centavos, dia = excluded.dia`)
    .bind(eu.id, valor, dia, hojeBR()).run();
  await registrarProgramados(env);
  return json({ ok: true });
}

async function apagarProgramado(env, eu) {
  await env.DB.prepare('DELETE FROM programados WHERE pessoa_id = ?').bind(eu.id).run();
  return json({ ok: true });
}

async function confirmarProgramado(env, eu, id) {
  await doDono(env, eu, id);
  await env.DB.prepare("UPDATE movimentos SET origem = 'programado_ok', atualizado_em = datetime('now') WHERE id = ? AND origem = 'programado'").bind(id).run();
  return json({ ok: true });
}

/** Registra o aporte programado do mês (e o do mês passado, se o agendamento falhou) de quem já chegou no dia. */
async function registrarProgramados(env) {
  const hoje = hojeBR();
  const lista = (await env.DB.prepare('SELECT * FROM programados').all()).results;
  for (const p of lista) {
    for (const ym of [mesAnterior(hoje.slice(0, 7)), hoje.slice(0, 7)]) {
      const data = `${ym}-${String(p.dia).padStart(2, '0')}`;
      if (data > hoje || data < p.desde || (p.ultimo_mes && p.ultimo_mes >= ym)) continue;
      // marca o mês antes de registrar: o app e o agendamento ao mesmo tempo não registram duas vezes
      const r = await env.DB.prepare('UPDATE programados SET ultimo_mes = ? WHERE pessoa_id = ? AND (ultimo_mes IS NULL OR ultimo_mes < ?)')
        .bind(ym, p.pessoa_id, ym).run();
      if (!r.meta?.changes) continue;
      p.ultimo_mes = ym;
      // a pessoa já registrou esse aporte (ou disse que o mês não deu): não duplica
      const ja = await env.DB.prepare(`SELECT 1 FROM movimentos WHERE pessoa_id = ? AND substr(data, 1, 7) = ?
          AND (tipo = 'pulo' OR (tipo = 'aporte' AND valor_centavos = ?)) LIMIT 1`).bind(p.pessoa_id, ym, p.valor_centavos).first();
      if (ja) continue;
      await env.DB.prepare("INSERT INTO movimentos (pessoa_id, ativo, data, tipo, valor_centavos, origem, obs) VALUES (?, 'TESOURO_RESERVA', ?, 'aporte', ?, 'programado', 'Compra programada')")
        .bind(p.pessoa_id, data, p.valor_centavos).run();
    }
  }
}

/** AAAA-MM daqui a [n] meses. */
function somarMeses(ym, n) {
  const [a, m] = ym.split('-').map(Number);
  const t = a * 12 + (m - 1) + n;
  return `${Math.floor(t / 12)}-${String((t % 12) + 1).padStart(2, '0')}`;
}

function mesAnterior(ym) {
  const [y, m] = ym.split('-').map(Number);
  return m === 1 ? `${y - 1}-12` : `${y}-${String(m - 1).padStart(2, '0')}`;
}

/* ------------------------------------------------------------------ cartela da viagem */
// Casas de R$ 5 a R$ 50 que somam um extra; cada aporte extra risca uma casa do mesmo valor.

async function criarCartela(req, env, eu) {
  const b = await corpo(req);
  if (!Array.isArray(b.valores) || b.valores.length < 2 || b.valores.length > 80) throw new Erro(400, 'A cartela precisa ter de 2 a 80 casas');
  // 'semanas': desafio das 52 semanas (uma casa por semana); senão, a cartela da viagem
  const tipo = b.tipo === 'semanas' ? 'semanas' : 'cartela';
  if (tipo === 'semanas' && b.valores.length !== 52) throw new Erro(400, 'O desafio precisa ter 52 semanas');
  const valores = b.valores.map((v) => inteiro(v, 100, 100_000, 'valor da casa'));
  const meta = b.meta_id == null ? null : (await metaPermitida(env, eu, inteiro(b.meta_id, 1, Number.MAX_SAFE_INTEGER, 'meta'))).id;
  const r = await env.DB.prepare('INSERT INTO cartelas (meta_id, valores, criado_por, tipo) VALUES (?, ?, ?, ?) RETURNING id')
    .bind(meta, JSON.stringify(valores), eu.id, tipo).first();
  return json({ id: r.id }, 201);
}

async function apagarCartela(env, id) {
  // os aportes que riscaram as casas continuam; só a cartela sai
  await env.DB.batch([
    env.DB.prepare('DELETE FROM cartela_casas WHERE cartela_id = ?').bind(id),
    env.DB.prepare('DELETE FROM cartelas WHERE id = ?').bind(id),
  ]);
  return json({ ok: true });
}

async function riscarCasa(req, env, eu, cartelaId, casa) {
  const c = await env.DB.prepare('SELECT valores, tipo FROM cartelas WHERE id = ?').bind(cartelaId).first();
  if (!c) throw new Erro(404, 'Cartela não encontrada');
  const valor = JSON.parse(c.valores)[casa];
  if (!valor) throw new Erro(404, 'Casa não encontrada');
  const b = await corpo(req);
  // casa riscada por um aporte que foi apagado volta a ficar livre
  await env.DB.prepare('DELETE FROM cartela_casas WHERE cartela_id = ? AND casa = ? AND movimento_id NOT IN (SELECT id FROM movimentos)')
    .bind(cartelaId, casa).run();
  const ocupada = await env.DB.prepare('SELECT 1 FROM cartela_casas WHERE cartela_id = ? AND casa = ?').bind(cartelaId, casa).first();
  if (ocupada) throw new Erro(409, 'Essa casa já foi riscada');
  if (b.movimento_id != null) {
    // aporte que já foi registrado: precisa ser de quem risca e ter o valor da casa
    const movId = inteiro(b.movimento_id, 1, Number.MAX_SAFE_INTEGER, 'movimento');
    const mov = await env.DB.prepare('SELECT pessoa_id, tipo, valor_centavos FROM movimentos WHERE id = ?').bind(movId).first();
    if (!mov || mov.tipo !== 'aporte') throw new Erro(404, 'Aporte não encontrado');
    if (mov.pessoa_id !== eu.id) throw new Erro(403, 'Só quem aportou pode riscar com esse aporte');
    if (mov.valor_centavos !== valor) throw new Erro(409, 'O aporte não tem o valor da casa');
    const usado = await env.DB.prepare('SELECT 1 FROM cartela_casas c JOIN movimentos m ON m.id = c.movimento_id WHERE c.movimento_id = ?').bind(movId).first();
    if (usado) throw new Erro(409, 'Esse aporte já riscou uma casa');
    await env.DB.prepare('INSERT INTO cartela_casas (cartela_id, casa, movimento_id, pessoa_id) VALUES (?, ?, ?, ?)').bind(cartelaId, casa, movId, eu.id).run();
    return json({ ok: true, movimento_id: movId }, 201);
  }
  // registra o aporte do valor da casa, com a data de hoje, e risca a casa junto (tudo ou nada)
  try {
    const r = await env.DB.batch([
      env.DB.prepare("INSERT INTO movimentos (pessoa_id, ativo, data, tipo, valor_centavos, origem, obs) VALUES (?, 'TESOURO_RESERVA', ?, 'aporte', ?, 'manual', ?) RETURNING id")
        .bind(eu.id, hojeBR(), valor, c.tipo === 'semanas' ? `52 semanas: semana ${casa + 1}` : 'Cartela da viagem'),
      env.DB.prepare('INSERT INTO cartela_casas (cartela_id, casa, movimento_id, pessoa_id) VALUES (?, ?, last_insert_rowid(), ?)').bind(cartelaId, casa, eu.id),
    ]);
    return json({ ok: true, movimento_id: r[0].results[0].id }, 201);
  } catch (e) {
    console.error('cartela', e);
    throw new Erro(409, 'Essa casa já foi riscada');
  }
}

async function desmarcarCasa(env, cartelaId, casa) {
  // só tira o risco: o aporte continua registrado
  await env.DB.prepare('DELETE FROM cartela_casas WHERE cartela_id = ? AND casa = ?').bind(cartelaId, casa).run();
  return json({ ok: true });
}

/* ------------------------------------------------------------------ agenda */
// Agenda de cada pessoa (Google Agenda, a do iPhone, Outlook...): um link secreto que a agenda assina e busca sozinha,
// algumas vezes por dia. Só datas e nomes: a viagem, os prazos das metas, os cancelamentos grátis, as tarefas da
// viagem, os vencimentos dos investimentos da pessoa, os dias de aporte e o aniversário do fundo. Nenhum valor.
// O banco guarda só o resumo (SHA-256) do segredo: o link inteiro fica no celular que o criou.

async function verAgenda(env, eu) {
  const a = await env.DB.prepare('SELECT criada_em, buscada_em FROM agendas WHERE pessoa_id = ?').bind(eu.id).first();
  return json(a ? { ativa: true, criada_em: a.criada_em, buscada_em: a.buscada_em } : { ativa: false });
}

/** Cria o link da agenda ou troca por um novo: o antigo para de funcionar na hora. */
async function criarAgenda(env, eu) {
  const token = segredo();
  await env.DB.prepare(
    `INSERT INTO agendas (pessoa_id, token_hash) VALUES (?, ?)
     ON CONFLICT(pessoa_id) DO UPDATE SET token_hash = excluded.token_hash, criada_em = datetime('now'), buscada_em = NULL`,
  ).bind(eu.id, await sha256(token)).run();
  return json({ caminho: `/agenda/${token}.ics` }, 201);
}

async function apagarAgenda(env, eu) {
  await env.DB.prepare('DELETE FROM agendas WHERE pessoa_id = ?').bind(eu.id).run();
  return json({ ok: true });
}

/** O arquivo da agenda (iCalendar), buscado pela agenda da pessoa sem login. */
async function agendaIcs(env, token) {
  const ag = await env.DB.prepare('SELECT pessoa_id FROM agendas WHERE token_hash = ?').bind(await sha256(token)).first();
  if (!ag) throw new Erro(404, 'Rota não encontrada');
  const eu = ag.pessoa_id;
  // a última busca (anotada no máximo uma vez por hora): o app mostra que a agenda está buscando
  await env.DB.prepare(
    "UPDATE agendas SET buscada_em = datetime('now') WHERE pessoa_id = ? AND (buscada_em IS NULL OR buscada_em < datetime('now', '-1 hour'))",
  ).bind(eu).run();
  const [pessoa, metas, compras, tarefas, invs, prog, primeiro] = await Promise.all([
    env.DB.prepare('SELECT dia_lembrete, lembrete_ativo FROM pessoas WHERE id = ?').bind(eu).first(),
    // metas do casal e as da própria pessoa (as pessoais da outra pessoa ficam de fora)
    env.DB.prepare("SELECT id, nome, prazo, ida, orcamento, pausa FROM metas WHERE dono = 'casal' OR dono = ? ORDER BY id").bind(String(eu)).all(),
    env.DB.prepare('SELECT id, meta_id, descricao, cancelar_ate FROM compras WHERE cancelar_ate IS NOT NULL ORDER BY id').all(),
    env.DB.prepare('SELECT id, meta_id, item, prazo FROM checklist WHERE prazo IS NOT NULL AND feito_em IS NULL ORDER BY id').all(),
    env.DB.prepare('SELECT id, nome, vencimento FROM investimentos WHERE pessoa_id = ? AND vencimento IS NOT NULL ORDER BY id').bind(eu).all(),
    env.DB.prepare('SELECT dia FROM programados WHERE pessoa_id = ?').bind(eu).first(),
    env.DB.prepare("SELECT MIN(data) AS d FROM movimentos WHERE tipo = 'aporte'").first(),
  ]);
  const ev = [];
  const metaDe = new Map(metas.results.map((g) => [g.id, g]));
  for (const g of metas.results) {
    if (g.ida) {
      let noites = 0;
      try {
        noites = Math.max(0, Math.round(Number(JSON.parse(g.orcamento || 'null')?.noites) || 0));
      } catch {}
      ev.push({ uid: `viagem-${g.id}`, ini: g.ida, dias: noites + 1, titulo: `✈️ ${g.nome}`,
        desc: noites ? `A viagem: ${noites === 1 ? '1 noite' : `${noites} noites`}, da ida à volta.` : 'O dia da ida.' });
    }
    if (g.prazo && g.prazo !== SEM_PRAZO) {
      ev.push({ uid: `prazo-${g.id}`, ini: ultimoDiaDoMes(g.prazo), titulo: `🎯 Prazo da meta: ${g.nome}`,
        desc: 'O mês combinado para o dinheiro da meta estar guardado.' });
    }
    const pausa = lerPausa(g.pausa);
    if (pausa) ev.push({ uid: `pausa-${g.id}`, ini: `${pausa.ate}-01`, titulo: `▶️ A meta volta da pausa: ${g.nome}` });
  }
  for (const c of compras.results) {
    const g = metaDe.get(c.meta_id);
    if (g) ev.push({ uid: `cancelar-${c.id}`, ini: c.cancelar_ate, titulo: `↩️ Último dia para cancelar grátis: ${c.descricao}`, desc: `Compra da meta ${g.nome}.` });
  }
  for (const t of tarefas.results) {
    const g = metaDe.get(t.meta_id);
    if (g) ev.push({ uid: `tarefa-${t.id}`, ini: t.prazo, titulo: `📋 ${t.item}`, desc: `Tarefa da meta ${g.nome}. Marcada como feita no app, ela sai da agenda.` });
  }
  for (const i of invs.results) {
    ev.push({ uid: `vencimento-${i.id}`, ini: i.vencimento, titulo: `🏦 Vence: ${i.nome}`, desc: 'O dinheiro volta para a conta. Decidam para onde ele vai.' });
  }
  // dias de aporte, dos 3 meses passados aos próximos 12: o da compra programada no banco ou o do lembrete
  const [ano, mes] = hojeBR().split('-').map(Number);
  if (prog || pessoa?.lembrete_ativo) {
    for (let k = -3; k < 12; k++) {
      const dia = diaDoAporte(ano, mes + k, prog ? prog.dia : pessoa.dia_lembrete);
      ev.push({ uid: `aporte-${dia.slice(0, 7)}`, ini: dia, titulo: prog ? '🔁 Compra programada no banco' : '💰 Dia do aporte',
        desc: prog ? 'O banco compra sozinho; confiram no app.' : 'O dia combinado para o aporte no fundo do casal.' });
    }
  }
  // aniversário do fundo, a cada ano do primeiro aporte (29/02 comemora em 01/03 nos anos sem 29, como no app)
  if (primeiro?.d) {
    const [a0, m0, d0] = primeiro.d.split('-').map(Number);
    for (let n = 1; a0 + n <= ano + 1; n++) {
      ev.push({ uid: `aniversario-${n}`, ini: new Date(Date.UTC(a0 + n, m0 - 1, d0)).toISOString().slice(0, 10),
        titulo: `🎂 ${n === 1 ? '1 ano' : `${n} anos`} do fundo do casal`, desc: `O primeiro aporte foi em ${primeiro.d.split('-').reverse().join('/')}.` });
    }
  }
  return new Response(icsAgenda(eu, ev), {
    headers: {
      'Content-Type': 'text/calendar; charset=utf-8',
      'Content-Disposition': 'inline; filename="fundo-do-casal.ics"',
      'Cache-Control': 'private, no-store',
      'X-Robots-Tag': 'noindex',
    },
  });
}

const ultimoDiaDoMes = (ym) => new Date(Date.UTC(+ym.slice(0, 4), +ym.slice(5, 7), 0)).toISOString().slice(0, 10);

/** O dia do aporte no mês, como o lembrete do app (business_days.dart): 1 a 28 = dia fixo; 101 a 105 = 1º a 5º dia
 *  útil; 199 = último dia útil. [mes] vai de 1 a 12 e pode sair do ano (13 = janeiro do ano seguinte, 0 = dezembro do anterior). */
function diaDoAporte(ano, mes, codigo) {
  const iso = (t) => new Date(t).toISOString().slice(0, 10);
  if (codigo === 199) {
    let t = Date.UTC(ano, mes, 0);
    while (!diaUtil(iso(t))) t -= 864e5;
    return iso(t);
  }
  if (codigo < 100) return iso(Date.UTC(ano, mes - 1, Math.min(28, Math.max(1, codigo))));
  const n = Math.min(5, Math.max(1, codigo - 100));
  for (let t = Date.UTC(ano, mes - 1, 1), conta = 0; ; t += 864e5) {
    if (diaUtil(iso(t)) && ++conta === n) return iso(t);
  }
}

/** O arquivo iCalendar (RFC 5545): eventos de dia inteiro, que não ocupam a agenda, em linhas de até 75 bytes. */
function icsAgenda(pessoaId, eventos) {
  const esc = (s) => String(s).replace(/\\/g, '\\\\').replace(/;/g, '\\;').replace(/,/g, '\\,').replace(/\r?\n/g, '\\n');
  const data = (d) => d.replace(/-/g, '');
  const agora = new Date().toISOString().replace(/[-:]/g, '').replace(/\.\d+Z$/, 'Z');
  const linhas = [
    'BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Fundo do Casal//Agenda//PT', 'CALSCALE:GREGORIAN', 'METHOD:PUBLISH',
    'X-WR-CALNAME:Fundo do Casal', 'X-WR-CALDESC:Datas do Fundo do Casal\\, sem valores', 'X-WR-TIMEZONE:America/Sao_Paulo',
    'REFRESH-INTERVAL;VALUE=DURATION:PT6H', 'X-PUBLISHED-TTL:PT6H',
  ];
  for (const e of eventos) {
    // data estragada no banco não derruba a agenda inteira: o evento fica de fora
    if (!/^\d{4}-\d{2}-\d{2}$/.test(e.ini || '') || isNaN(Date.parse(`${e.ini}T12:00:00Z`))) continue;
    linhas.push(
      'BEGIN:VEVENT',
      `UID:${e.uid}-${pessoaId}@fundo-do-casal`,
      `DTSTAMP:${agora}`,
      `DTSTART;VALUE=DATE:${data(e.ini)}`,
      `DTEND;VALUE=DATE:${data(somarDias(e.ini, e.dias || 1))}`,
      `SUMMARY:${esc(e.titulo)}`,
      ...(e.desc ? [`DESCRIPTION:${esc(e.desc)}`] : []),
      'TRANSP:TRANSPARENT',
      'END:VEVENT',
    );
  }
  linhas.push('END:VCALENDAR');
  return linhas.map(dobrarIcs).join('\r\n') + '\r\n';
}

/** Linha com mais de 75 bytes continua na seguinte, que começa com um espaço (sem cortar um caractere no meio). */
function dobrarIcs(linha) {
  const enc = new TextEncoder();
  if (enc.encode(linha).length <= 75) return linha;
  const partes = [];
  let atual = '';
  let tam = 0;
  for (const ch of linha) {
    const n = enc.encode(ch).length;
    if (tam + n > (partes.length ? 74 : 75)) {
      partes.push(atual);
      atual = '';
      tam = 0;
    }
    atual += ch;
    tam += n;
  }
  partes.push(atual);
  return partes.join('\r\n ');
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
function numero(v, min, max, nome) {
  const n = Number(v);
  if (!Number.isFinite(n) || n < min || n > max) throw new Erro(400, `Valor inválido: ${nome}`);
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
