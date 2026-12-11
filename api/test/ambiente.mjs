// Ambiente dos testes do servidor: o worker de verdade rodando no Miniflare (o mesmo motor do Cloudflare),
// com um banco D1 vazio na memória criado pelo schema.sql. Nada sai para a internet: Selic, IPCA e
// cotações de fora respondem "fora do ar", e os testes já colocam no banco o que o servidor precisa.
import { Miniflare, convertV4MiniflareOptions } from 'miniflare';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const raiz = (p) => fileURLToPath(new URL(`../${p}`, import.meta.url));

/** Comandos do schema.sql, um por vez (sem comentários). */
export function comandos(sql) {
  return sql
    .split('\n')
    .map((l) => l.replace(/\s--.*$/, '').replace(/^\s*--.*$/, ''))
    .join('\n')
    .split(/;\s*(?:\n|$)/)
    .map((c) => c.trim())
    .filter(Boolean);
}

export const hojeBR = () => new Date(Date.now() - 3 * 3600e3).toISOString().slice(0, 10);
export const mesBR = () => hojeBR().slice(0, 7);
export function somarMeses(ym, n) {
  const [a, m] = ym.split('-').map(Number);
  const t = a * 12 + (m - 1) + n;
  return `${Math.floor(t / 12)}-${String((t % 12) + 1).padStart(2, '0')}`;
}

export async function iniciar() {
  const foraDoAr = [];
  // formato de opções do Miniflare 4, convertido para o atual
  const mf = new Miniflare(convertV4MiniflareOptions({
    modules: true,
    scriptPath: raiz('src/worker.js'),
    compatibilityDate: '2026-11-01',
    d1Databases: { DB: 'testes' },
    bindings: { DEV_LOGIN: '1' },
    outboundService: (req) => {
      foraDoAr.push(req.url);
      return new Response('fora do ar (teste)', { status: 503 });
    },
  }));
  const db = await mf.getD1Database('DB');
  for (const c of comandos(readFileSync(raiz('schema.sql'), 'utf8'))) await db.prepare(c).run();
  // o que o servidor buscaria lá fora ao abrir o app: Selic de hoje, IPCA e cotações
  await db.batch([
    db.prepare('INSERT INTO selic (data, taxa) VALUES (?, ?)').bind(hojeBR(), 0.055131),
    db.prepare('INSERT INTO ipca (mes, variacao) VALUES (?, ?)').bind('2026-01', 0.33),
    db.prepare('INSERT INTO cotacao_atual (moeda, valor, buscado_em) VALUES (?, ?, ?)').bind('USD', 5.4, Date.now()),
  ]);

  const base = 'http://fundo.teste';
  /** Chamada à API; devolve { status, corpo, texto, headers }. */
  async function api(metodo, caminho, { token, corpo, headers = {} } = {}) {
    const r = await mf.dispatchFetch(base + caminho, {
      method: metodo,
      headers: {
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
        ...(corpo !== undefined ? { 'Content-Type': 'application/json' } : {}),
        ...headers,
      },
      body: corpo === undefined ? undefined : typeof corpo === 'string' ? corpo : JSON.stringify(corpo),
    });
    const texto = await r.text();
    let json = null;
    try {
      json = JSON.parse(texto);
    } catch {}
    return { status: r.status, corpo: json, texto, headers: r.headers };
  }

  /** Entra pelo login de teste e devolve o token e a pessoa. */
  async function entrar(email) {
    const r = await api('POST', '/auth/dev', { corpo: { email } });
    if (r.status !== 200) throw new Error(`login de teste falhou: ${r.status} ${r.texto}`);
    return { token: r.corpo.token, pessoa: r.corpo.pessoa };
  }

  return { mf, db, api, entrar, foraDoAr, fechar: () => mf.dispose() };
}
