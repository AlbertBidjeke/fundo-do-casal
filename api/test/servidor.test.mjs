// Testes do servidor: rodam o worker de verdade num banco vazio (veja ambiente.mjs).
//   cd api; npm test
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { iniciar, hojeBR, mesBR, somarMeses } from './ambiente.mjs';

let a, ele, ela;
before(async () => {
  a = await iniciar();
  ele = await a.entrar('ele@teste');
  ela = await a.entrar('ela@teste');
});
after(async () => {
  await a?.fechar();
});

const dados = async (quem = ele) => {
  const r = await a.api('GET', '/dados', { token: quem.token });
  assert.equal(r.status, 200, r.texto);
  return r.corpo;
};
const metaNova = async (quem, campos = {}) => {
  const r = await a.api('POST', '/metas', {
    token: quem.token,
    corpo: { nome: 'Meta', alvo_centavos: 100_000_00, prazo: somarMeses(mesBR(), 12), ...campos },
  });
  assert.equal(r.status, 201, r.texto);
  return r.corpo.id;
};
const metaDe = async (id, quem = ele) => (await dados(quem)).metas.find((m) => m.id === id);

test('só a página inicial é pública; o resto pede uma sessão válida', async () => {
  assert.equal((await a.api('GET', '/')).status, 200);
  assert.equal((await a.api('GET', '/dados')).status, 401);
  assert.equal((await a.api('GET', '/dados', { token: 'x'.repeat(43) })).status, 401);
  assert.equal((await a.api('GET', '/nao-existe', { token: ele.token })).status, 404);
  assert.deepEqual(a.foraDoAr, [], 'abrir o app não deveria buscar nada lá fora com a Selic e as cotações em dia');
});

test('convite serve uma vez só, vence, e muitos erros bloqueiam por uma hora', async () => {
  await a.db.prepare("INSERT INTO pessoas (email, nome) VALUES ('convidada@teste', 'Convidada')").run();
  const pessoa = await a.db.prepare("SELECT id FROM pessoas WHERE email = 'convidada@teste'").first();
  const hash = (c) => createHash('sha256').update(c).digest('hex');
  await a.db.batch([
    a.db.prepare("INSERT INTO convites (codigo_hash, pessoa_id, expira_em) VALUES (?, ?, datetime('now', '+1 day'))").bind(hash('ABCD2345'), pessoa.id),
    a.db.prepare("INSERT INTO convites (codigo_hash, pessoa_id, expira_em) VALUES (?, ?, datetime('now', '-1 minute'))").bind(hash('VENC1234'), pessoa.id),
    a.db.prepare("INSERT INTO convites (codigo_hash, pessoa_id, expira_em) VALUES (?, ?, datetime('now', '+1 day'))").bind(hash('BLOQ5678'), pessoa.id),
  ]);
  const ok = await a.api('POST', '/auth/convite', { corpo: { codigo: 'abcd-2345' } }); // minúsculas e traço valem
  assert.equal(ok.status, 200, ok.texto);
  assert.equal(ok.corpo.pessoa.email, 'convidada@teste');
  assert.equal((await a.api('GET', '/dados', { token: ok.corpo.token })).status, 200);
  assert.equal((await a.api('POST', '/auth/convite', { corpo: { codigo: 'ABCD2345' } })).status, 403, 'segunda vez');
  assert.equal((await a.api('POST', '/auth/convite', { corpo: { codigo: 'VENC1234' } })).status, 403, 'vencido');

  await a.db.prepare('DELETE FROM tentativas').run();
  for (let i = 0; i < 10; i++) assert.equal((await a.api('POST', '/auth/convite', { corpo: { codigo: `ERRADO${i}00` } })).status, 403);
  assert.equal((await a.api('POST', '/auth/convite', { corpo: { codigo: 'BLOQ5678' } })).status, 429, 'bloqueia até o código certo');
  await a.db.prepare('DELETE FROM tentativas').run();
  assert.equal((await a.api('POST', '/auth/convite', { corpo: { codigo: 'BLOQ5678' } })).status, 200);
});

test('sair desliga a sessão só deste aparelho', async () => {
  const outro = await a.entrar('ele@teste');
  assert.equal((await a.api('POST', '/auth/sair', { token: outro.token })).status, 200);
  assert.equal((await a.api('GET', '/dados', { token: outro.token })).status, 401);
  assert.equal((await a.api('GET', '/dados', { token: ele.token })).status, 200);
});

test('aportes: valida, só quem registrou mexe, e apagar dá para desfazer', async () => {
  const novo = (corpo, quem = ele) => a.api('POST', '/movimentos', { token: quem.token, corpo });
  assert.equal((await novo({ tipo: 'aporte', data: '2999-01-01', valor_centavos: 100 })).status, 400, 'data no futuro');
  assert.equal((await novo({ tipo: 'doacao', data: hojeBR(), valor_centavos: 100 })).status, 400, 'tipo');
  assert.equal((await novo({ tipo: 'aporte', data: hojeBR(), valor_centavos: 0 })).status, 400, 'valor zero');
  assert.equal((await novo({ tipo: 'aporte', data: '2026-02-30', valor_centavos: 100 })).status, 400, 'data que não existe');
  const r = await novo({ tipo: 'aporte', data: hojeBR(), valor_centavos: 150_00, obs: 'teste' });
  assert.equal(r.status, 201, r.texto);
  const id = r.corpo.id;

  const editar = { tipo: 'aporte', data: hojeBR(), valor_centavos: 180_00 };
  assert.equal((await a.api('PUT', `/movimentos/${id}`, { token: ela.token, corpo: editar })).status, 403);
  assert.equal((await a.api('DELETE', `/movimentos/${id}`, { token: ela.token })).status, 403);
  assert.equal((await a.api('PUT', `/movimentos/${id}`, { token: ele.token, corpo: editar })).status, 200);
  assert.equal((await dados()).movimentos.find((m) => m.id === id).valor_centavos, 180_00);

  const apagado = await a.api('DELETE', `/movimentos/${id}`, { token: ele.token });
  assert.equal(apagado.status, 200);
  assert.equal((await dados()).movimentos.some((m) => m.id === id), false);
  assert.equal((await a.api('POST', `/desfazer/${apagado.corpo.desfazer}`, { token: ela.token })).status, 404, 'só quem apagou desfaz');
  assert.equal((await a.api('POST', `/desfazer/${apagado.corpo.desfazer}`, { token: ele.token })).status, 200);
  const volta = (await dados()).movimentos.find((m) => m.id === id);
  assert.equal(volta?.valor_centavos, 180_00, 'volta com o mesmo número e valor');
  assert.equal((await a.api('POST', `/desfazer/${apagado.corpo.desfazer}`, { token: ele.token })).status, 404, 'desfazer uma vez só');
});

test('metas: valida os campos e respeita a meta pessoal do outro', async () => {
  const base = { nome: 'Carro', alvo_centavos: 50_000_00, prazo: somarMeses(mesBR(), 24) };
  const nova = (corpo) => a.api('POST', '/metas', { token: ele.token, corpo: { ...base, ...corpo } });
  assert.equal((await nova({ prazo: '2027-13' })).status, 400);
  assert.equal((await nova({ nome: '  ' })).status, 400);
  assert.equal((await nova({ alvo_centavos: 50 })).status, 400);
  assert.equal((await nova({ moeda: 'XYZ' })).status, 400);
  assert.equal((await nova({ ida: '2027-02-30' })).status, 400);

  const minha = await metaNova(ele, { nome: 'Só minha', dono: 'eu' });
  assert.equal((await metaDe(minha)).dono, String(ele.pessoa.id));
  assert.equal((await a.api('PUT', `/metas/${minha}`, { token: ela.token, corpo: base })).status, 403);
  assert.equal((await a.api('DELETE', `/metas/${minha}`, { token: ela.token })).status, 403);
  assert.equal((await a.api('DELETE', `/metas/${minha}`, { token: ele.token })).status, 200);
  assert.equal(await metaDe(minha), undefined);
});

test('metas corrigidas pelo IPCA guardam o mês dos preços do valor', async () => {
  const id = await metaNova(ele, { nome: 'Casa', corrigir_ipca: true });
  let m = await metaDe(id);
  assert.equal(m.corrigir_ipca, true);
  assert.equal(m.ipca_desde, mesBR());

  await a.db.prepare("UPDATE metas SET ipca_desde = '2026-01' WHERE id = ?").bind(id).run();
  const corpo = { nome: 'Casa', alvo_centavos: m.alvo_centavos, prazo: m.prazo };
  // app antigo: sem corrigir_ipca nem ipca_desde, o valor de antes mantém a escolha e o mês
  assert.equal((await a.api('PUT', `/metas/${id}`, { token: ela.token, corpo })).status, 200);
  m = await metaDe(id);
  assert.equal(m.corrigir_ipca, true);
  assert.equal(m.ipca_desde, '2026-01');
  // valor novo: preços de agora
  await a.api('PUT', `/metas/${id}`, { token: ela.token, corpo: { ...corpo, alvo_centavos: m.alvo_centavos + 100_00 } });
  assert.equal((await metaDe(id)).ipca_desde, mesBR());
  // o app manda o mês; mês no futuro não vale
  await a.api('PUT', `/metas/${id}`, { token: ela.token, corpo: { ...corpo, ipca_desde: '2026-03' } });
  assert.equal((await metaDe(id)).ipca_desde, '2026-03');
  await a.api('PUT', `/metas/${id}`, { token: ela.token, corpo: { ...corpo, alvo_centavos: 1_000_00, ipca_desde: somarMeses(mesBR(), 2) } });
  assert.equal((await metaDe(id)).ipca_desde, mesBR());

  const dolar = await metaNova(ele, { nome: 'Viagem', moeda: 'USD', corrigir_ipca: true });
  m = await metaDe(dolar);
  assert.equal(m.corrigir_ipca, false, 'meta em outra moeda não corrige pelo IPCA');
  assert.equal(m.ipca_desde, null);
});

test('compra paga pelo fundo vira saque de cada um e volta ao apagar', async () => {
  const meta = await metaNova(ele, { nome: 'Chile', moeda: 'CLP' });
  const compra = (corpo, quem = ele, id) =>
    a.api(id ? 'PUT' : 'POST', id ? `/compras/${id}` : '/compras', {
      token: quem.token,
      corpo: { meta_id: meta, item: 'passagens', descricao: 'Voo', data: hojeBR(), valor: 1200, valor_brl_centavos: 1200_00, origem: 'fundo', ...corpo },
    });
  const saques = [{ pessoa_id: ele.pessoa.id, valor_centavos: 700_00 }, { pessoa_id: ela.pessoa.id, valor_centavos: 500_00 }];
  assert.equal((await compra({ saques: [{ pessoa_id: ele.pessoa.id, valor_centavos: 700_00 }] })).status, 400, 'saques precisam somar o valor');
  assert.equal((await compra({ saques, item: 'iate' })).status, 400);
  const r = await compra({ saques });
  assert.equal(r.status, 201, r.texto);
  const daCompra = (d) => d.movimentos.filter((m) => m.origem === 'compra' && m.obs === 'Compra da viagem: Voo');
  let movs = daCompra(await dados());
  assert.deepEqual(movs.map((m) => [m.pessoa_id, m.tipo, m.valor_centavos]).sort(), [[ele.pessoa.id, 'saque', 700_00], [ela.pessoa.id, 'saque', 500_00]].sort());
  // o saque de uma compra só muda pela compra
  assert.equal((await a.api('DELETE', `/movimentos/${movs[0].id}`, { token: movs[0].pessoa_id === ele.pessoa.id ? ele.token : ela.token })).status, 409);

  assert.equal((await compra({ valor_brl_centavos: 1000_00, saques: [{ pessoa_id: ela.pessoa.id, valor_centavos: 1000_00 }] }, ela, r.corpo.id)).status, 200);
  movs = daCompra(await dados());
  assert.deepEqual(movs.map((m) => [m.pessoa_id, m.valor_centavos]), [[ela.pessoa.id, 1000_00]], 'editar troca os saques');

  const apagada = await a.api('DELETE', `/compras/${r.corpo.id}`, { token: ele.token });
  assert.equal(apagada.status, 200);
  let d = await dados();
  assert.equal(daCompra(d).length, 0);
  assert.equal(d.compras.some((c) => c.id === r.corpo.id), false);
  assert.equal((await a.api('POST', `/desfazer/${apagada.corpo.desfazer}`, { token: ele.token })).status, 200);
  d = await dados();
  assert.equal(daCompra(d).length, 1);
  assert.equal(d.compras.find((c) => c.id === r.corpo.id)?.valor_brl_centavos, 1000_00);
});

test('apagar a meta leva as compras e solta os investimentos dela', async () => {
  const meta = await metaNova(ele, { nome: 'Some' });
  await a.api('POST', '/compras', {
    token: ele.token,
    corpo: { meta_id: meta, item: 'outro', descricao: 'Coisa', data: hojeBR(), valor: 10, valor_brl_centavos: 10_00, origem: 'fora' },
  });
  const inv = await a.api('POST', '/investimentos', { token: ele.token, corpo: { nome: 'CDB da meta', tipo: 'cdi', taxa: 100, meta_id: meta } });
  assert.equal(inv.status, 201, inv.texto);
  assert.equal((await a.api('DELETE', `/metas/${meta}`, { token: ela.token })).status, 200);
  const d = await dados();
  assert.equal(d.compras.some((c) => c.meta_id === meta), false);
  assert.equal(d.investimentos.find((x) => x.id === inv.corpo.id).meta_id, null);
});

test('outros investimentos: valida e só quem cadastrou altera', async () => {
  const novo = (corpo) => a.api('POST', '/investimentos', { token: ele.token, corpo: { nome: 'CDB Banco', tipo: 'cdi', taxa: 110, ...corpo } });
  assert.equal((await novo({ tipo: 'poupanca' })).status, 400);
  assert.equal((await novo({ taxa: 500 })).status, 400, '% do CDI fora da faixa');
  assert.equal((await novo({ primeira: { data: '2025-12-01', valor_centavos: 100_00 } })).status, 400, 'aplicação antes de 2026');
  const r = await novo({ vencimento: '2027-10-15', primeira: { data: hojeBR(), valor_centavos: 2500_00 } });
  assert.equal(r.status, 201, r.texto);
  const d = await dados();
  assert.equal(d.investimentos.find((x) => x.id === r.corpo.id).vencimento, '2027-10-15');
  assert.equal(d.inv_movimentos.filter((x) => x.investimento_id === r.corpo.id).length, 1);
  const corpo = { nome: 'CDB', tipo: 'cdi', taxa: 120 };
  assert.equal((await a.api('PUT', `/investimentos/${r.corpo.id}`, { token: ela.token, corpo })).status, 403);
  assert.equal((await a.api('PUT', `/investimentos/${r.corpo.id}`, { token: ele.token, corpo: { ...corpo, tipo: 'pre', taxa: 12 } })).status, 400, 'tipo não muda');
  assert.equal((await a.api('PUT', `/investimentos/${r.corpo.id}`, { token: ele.token, corpo })).status, 200);
});

test('divisão do fundo: porcentagens não passam de 100%', async () => {
  const salvar = (corpo) => a.api('PUT', '/config/divisao', { token: ela.token, corpo });
  assert.equal((await salvar({ modo: 'porcentagem', pct: { 1: 60, 2: 50 } })).status, 400);
  assert.equal((await salvar({ modo: 'sorteio' })).status, 400);
  assert.equal((await salvar({ modo: 'ordem', ordem: [2, 1] })).status, 200);
  assert.deepEqual(JSON.parse((await dados()).config.divisao_metas), { modo: 'ordem', ordem: [2, 1], pct: {} });
  await a.db.prepare("DELETE FROM config WHERE chave = 'divisao_metas'").run();
});

test('aporte programado entra uma vez por mês, sem duplicar', async () => {
  const quem = await a.entrar('programado@teste');
  assert.equal((await a.api('PUT', '/programado', { token: quem.token, corpo: { valor_centavos: 200_00, dia: 29 } })).status, 400);
  assert.equal((await a.api('PUT', '/programado', { token: quem.token, corpo: { valor_centavos: 200_00, dia: 1 } })).status, 200);
  // como se estivesse ligado desde o começo do ano: entram o mês passado e o mês atual (dia 1 já passou)
  await a.db.prepare("UPDATE programados SET desde = '2026-01-01', ultimo_mes = NULL WHERE pessoa_id = ?").bind(quem.pessoa.id).run();
  const doProgramado = async () => (await dados(quem)).movimentos.filter((m) => m.pessoa_id === quem.pessoa.id && m.origem === 'programado');
  const movs = await doProgramado();
  assert.deepEqual(movs.map((m) => m.data).sort(), [`${somarMeses(mesBR(), -1)}-01`, `${mesBR()}-01`]);
  assert.equal((await doProgramado()).length, 2, 'abrir de novo não duplica');
  assert.equal((await a.api('POST', `/movimentos/${movs[0].id}/confirmar`, { token: ele.token })).status, 403, 'só a própria pessoa confirma');
  assert.equal((await a.api('POST', `/movimentos/${movs[0].id}/confirmar`, { token: quem.token })).status, 200);
  assert.equal((await doProgramado()).length, 1);
});

test('cada migração está no schema.sql e no publicar.ps1', () => {
  const ler = (p) => readFileSync(fileURLToPath(new URL(`../${p}`, import.meta.url)), 'utf8');
  const schema = ler('schema.sql');
  const publicar = ler('../publicar.ps1');
  const pasta = fileURLToPath(new URL('../migracoes/', import.meta.url));
  for (const arq of readdirSync(pasta).filter((f) => f.endsWith('.sql'))) {
    const colunas = [...readFileSync(pasta + arq, 'utf8').matchAll(/ALTER TABLE (\w+) ADD COLUMN (\w+)/gi)].map(([, t, c]) => [t, c]);
    if (!colunas.length) continue;
    // o publicar.ps1 roda a migração quando falta uma das colunas dela (basta conferir uma)
    assert.ok(colunas.some(([t, c]) => publicar.includes(`@('${t}', '${c}', '${arq}')`)), `${arq} não está na lista do publicar.ps1`);
    for (const [tabela, coluna] of colunas) {
      const tab = schema.match(new RegExp(`CREATE TABLE IF NOT EXISTS ${tabela} \\(([\\s\\S]*?)\\n\\);`));
      assert.ok(tab && new RegExp(`^\\s*${coluna}\\s`, 'm').test(tab[1]), `schema.sql: falta ${tabela}.${coluna} (${arq})`);
    }
  }
});

test('pausar a meta: a volta é num mês futuro, retomar guarda o que passou e adiar empurra o prazo', async () => {
  const prazo = somarMeses(mesBR(), 12);
  const id = await metaNova(ele, { nome: 'Carro', prazo });
  const pausar = (corpo, quem = ele) => a.api('PUT', `/metas/${id}/pausa`, { token: quem.token, corpo });
  assert.equal((await pausar({ ate: mesBR() })).status, 400, 'a volta precisa ser depois deste mês');
  assert.equal((await pausar({ ate: somarMeses(mesBR(), 25) })).status, 400, 'no máximo 24 meses');
  assert.equal((await pausar({ ate: somarMeses(mesBR(), 3), centavos: -1 })).status, 400);
  assert.equal((await pausar({ ate: somarMeses(mesBR(), 3), centavos: 1234_00, adiar_meses: 3 }, ela)).status, 200, 'meta do casal: os dois pausam');
  let m = await metaDe(id);
  assert.deepEqual(JSON.parse(m.pausa), { desde: mesBR(), ate: somarMeses(mesBR(), 3), centavos: 1234_00 });
  assert.equal(m.prazo, somarMeses(prazo, 3));
  // mudar a volta de uma pausa que já corre mantém o começo e a parte guardada
  assert.equal((await pausar({ ate: somarMeses(mesBR(), 6), centavos: 1 })).status, 200);
  assert.deepEqual(JSON.parse((await metaDe(id)).pausa), { desde: mesBR(), ate: somarMeses(mesBR(), 6), centavos: 1234_00 });
  // editar a meta (o app manda a meta inteira, sem a pausa) não mexe na pausa
  await a.api('PUT', `/metas/${id}`, { token: ela.token, corpo: { nome: 'Carro novo', alvo_centavos: 100_000_00, prazo: m.prazo } });
  assert.ok((await metaDe(id)).pausa);
  // retomar no mesmo mês em que pausou: a pausa some
  assert.equal((await pausar({ ate: null })).status, 200);
  assert.equal((await metaDe(id)).pausa, null);
  // pausa que começou antes: retomar termina a pausa neste mês e guarda o período
  const antiga = JSON.stringify({ desde: '2026-01', ate: somarMeses(mesBR(), 2), centavos: 5 });
  await a.db.prepare('UPDATE metas SET pausa = ? WHERE id = ?').bind(antiga, id).run();
  await pausar({ ate: null });
  assert.deepEqual(JSON.parse((await metaDe(id)).pausa), { desde: '2026-01', ate: mesBR(), centavos: 5 });
  await pausar({ ate: null });
  assert.deepEqual(JSON.parse((await metaDe(id)).pausa), { desde: '2026-01', ate: mesBR(), centavos: 5 }, 'retomar de novo não muda nada');

  const minha = await metaNova(ele, { nome: 'Minha', dono: 'eu' });
  assert.equal((await a.api('PUT', `/metas/${minha}/pausa`, { token: ela.token, corpo: { ate: somarMeses(mesBR(), 1) } })).status, 403);
  assert.equal((await a.api('PUT', '/metas/99999/pausa', { token: ele.token, corpo: { ate: null } })).status, 404);
});

test('meta sem prazo guarda 9999-12, e adiar não mexe nesse prazo', async () => {
  const id = await metaNova(ele, { nome: 'Um dia', prazo: '9999-12' });
  assert.equal((await metaDe(id)).prazo, '9999-12');
  await a.api('PUT', `/metas/${id}/pausa`, { token: ele.token, corpo: { ate: somarMeses(mesBR(), 2), centavos: 0, adiar_meses: 2 } });
  assert.equal((await metaDe(id)).prazo, '9999-12');
});

test('agenda: link secreto só com datas e nomes, sem valores; trocar ou desligar derruba o link antigo', async () => {
  const ics = (caminho) => a.api('GET', caminho);
  const daqui = (dias) => new Date(Date.now() - 3 * 3600e3 + dias * 864e5).toISOString().slice(0, 10);
  const id = async (sql, ...v) => (await a.db.prepare(`${sql} RETURNING id`).bind(...v).first()).id;
  assert.deepEqual((await a.api('GET', '/agenda', { token: ele.token })).corpo, { ativa: false });
  assert.equal((await ics(`/agenda/${'x'.repeat(43)}.ics`)).status, 404);
  assert.equal((await a.api('POST', '/agenda')).status, 401, 'criar o link pede login');

  // todos os valores têm 98765: nenhum pode aparecer na agenda
  const viagem = await id("INSERT INTO metas (dono, nome, alvo_centavos, prazo, ida, orcamento) VALUES ('casal', 'Chile, enfim', 98765432, ?, ?, ?)",
    somarMeses(mesBR(), 6), daqui(200), JSON.stringify({ noites: 7, hospedagem: 98765 }));
  const semPrazo = await id("INSERT INTO metas (dono, nome, alvo_centavos, prazo) VALUES ('casal', 'Um dia, quem sabe', 98765, '9999-12')");
  const dela = await id("INSERT INTO metas (dono, nome, alvo_centavos, prazo) VALUES (?, 'Só dela', 98765, ?)", String(ela.pessoa.id), somarMeses(mesBR(), 3));
  const compra = await id(
    "INSERT INTO compras (meta_id, item, descricao, data, valor, valor_brl_centavos, cancelar_ate) VALUES (?, 'hospedagem', 'Hotel; centro', ?, 98765.4, 98765, ?)",
    viagem, hojeBR(), daqui(30));
  const compraDela = await id(
    "INSERT INTO compras (meta_id, item, descricao, data, valor, valor_brl_centavos, cancelar_ate) VALUES (?, 'outro', 'Curso dela', ?, 98765, 98765, ?)",
    dela, hojeBR(), daqui(31));
  const tarefa = await id("INSERT INTO checklist (meta_id, item, prazo) VALUES (?, 'Tirar o passaporte', ?)", viagem, daqui(60));
  const feita = await id("INSERT INTO checklist (meta_id, item, prazo, feito_em) VALUES (?, 'Seguro viagem', ?, datetime('now'))", viagem, daqui(61));
  const cdb = await id("INSERT INTO investimentos (pessoa_id, nome, tipo, vencimento) VALUES (?, 'CDB do banco', 'cdi', ?)", ele.pessoa.id, daqui(90));
  const lci = await id("INSERT INTO investimentos (pessoa_id, nome, tipo, vencimento) VALUES (?, 'LCI dela', 'cdi', ?)", ela.pessoa.id, daqui(91));
  await a.db.batch([
    a.db.prepare("INSERT INTO movimentos (pessoa_id, data, tipo, valor_centavos) VALUES (?, '2026-01-02', 'aporte', 98765)").bind(ele.pessoa.id),
    a.db.prepare('DELETE FROM programados WHERE pessoa_id = ?').bind(ele.pessoa.id),
    a.db.prepare('UPDATE pessoas SET dia_lembrete = 7, lembrete_ativo = 1 WHERE id = ?').bind(ele.pessoa.id),
  ]);

  const criado = await a.api('POST', '/agenda', { token: ele.token });
  assert.equal(criado.status, 201, criado.texto);
  const { caminho } = criado.corpo;
  assert.match(caminho, /^\/agenda\/[A-Za-z0-9_-]{43}\.ics$/);
  const r = await ics(caminho);
  assert.equal(r.status, 200, r.texto);
  assert.match(r.headers.get('content-type'), /^text\/calendar/);
  assert.ok(r.texto.startsWith('BEGIN:VCALENDAR\r\n') && r.texto.endsWith('END:VCALENDAR\r\n'));
  for (const l of r.texto.split('\r\n')) assert.ok(Buffer.byteLength(l) <= 75, `linha com mais de 75 bytes: ${l}`);
  const t = r.texto.replace(/\r\n /g, ''); // junta as linhas dobradas
  const evento = (uid, texto = t, pessoa = ele) =>
    texto.match(new RegExp(`BEGIN:VEVENT\\r\\nUID:${uid}-${pessoa.pessoa.id}@fundo-do-casal\\r\\n[\\s\\S]*?END:VEVENT`))?.[0];
  const dia = (iso) => `DTSTART;VALUE=DATE:${iso.replace(/-/g, '')}\r\n`;
  const ate = (iso) => `DTEND;VALUE=DATE:${iso.replace(/-/g, '')}\r\n`;

  // a viagem vai da ida à volta (7 noites = 8 dias); vírgula e ponto e vírgula vão escapados
  const ida = evento(`viagem-${viagem}`);
  assert.ok(ida?.includes(dia(daqui(200))) && ida.includes(ate(daqui(208))), ida);
  assert.ok(ida.includes('Chile\\, enfim\r\n'), ida);
  // o prazo fica no último dia do mês; meta sem prazo não entra
  const mesPrazo = somarMeses(mesBR(), 6);
  const fim = new Date(Date.UTC(+mesPrazo.slice(0, 4), +mesPrazo.slice(5, 7), 0)).toISOString().slice(0, 10);
  assert.ok(evento(`prazo-${viagem}`)?.includes(dia(fim)));
  assert.equal(evento(`prazo-${semPrazo}`), undefined);
  assert.ok(evento(`cancelar-${compra}`)?.includes('Último dia para cancelar grátis: Hotel\\; centro'));
  assert.ok(evento(`tarefa-${tarefa}`)?.includes(dia(daqui(60))));
  assert.equal(evento(`tarefa-${feita}`), undefined, 'tarefa feita sai da agenda');
  assert.ok(evento(`vencimento-${cdb}`)?.includes('Vence: CDB do banco'));
  // o que é só da outra pessoa fica de fora
  for (const uid of [`prazo-${dela}`, `cancelar-${compraDela}`, `vencimento-${lci}`]) assert.equal(evento(uid), undefined, uid);
  // dias de aporte: dia 7, dos 3 meses passados aos próximos 12
  for (let k = -3; k < 12; k++) {
    const mes = somarMeses(mesBR(), k);
    assert.ok(evento(`aporte-${mes}`)?.includes(dia(`${mes}-07`)), mes);
  }
  assert.equal([...t.matchAll(/Dia do aporte/g)].length, 15);
  // aniversário do fundo: a cada ano do primeiro aporte
  const primeiro = (await a.db.prepare("SELECT MIN(data) AS d FROM movimentos WHERE tipo = 'aporte'").first()).d;
  assert.ok(evento('aniversario-1')?.includes(dia(`${+primeiro.slice(0, 4) + 1}${primeiro.slice(4)}`)));
  assert.ok(!t.includes('98765') && !t.includes('R$'), 'a agenda não mostra valores');

  // com a compra programada no banco, os dias de aporte passam a ser os dela
  await a.db.prepare("INSERT INTO programados (pessoa_id, valor_centavos, dia, desde) VALUES (?, 98765, 12, '2026-01-01')").bind(ele.pessoa.id).run();
  const comProg = (await ics(caminho)).texto.replace(/\r\n /g, '');
  assert.ok(evento(`aporte-${mesBR()}`, comProg)?.includes(dia(`${mesBR()}-12`)));
  assert.equal([...comProg.matchAll(/Compra programada no banco/g)].length, 15);
  assert.ok(!comProg.includes('Dia do aporte'));
  await a.db.prepare('DELETE FROM programados WHERE pessoa_id = ?').bind(ele.pessoa.id).run();

  // o app mostra que a agenda já buscou
  const st = (await a.api('GET', '/agenda', { token: ele.token })).corpo;
  assert.equal(st.ativa, true);
  assert.ok(st.buscada_em);
  // trocar o link: o antigo para de funcionar na hora
  const novo = (await a.api('POST', '/agenda', { token: ele.token })).corpo.caminho;
  assert.notEqual(novo, caminho);
  assert.equal((await ics(caminho)).status, 404);
  assert.equal((await ics(novo)).status, 200);
  // a outra pessoa tem a própria agenda: as coisas do casal e as dela, sem as pessoais dele
  const deEla = (await ics((await a.api('POST', '/agenda', { token: ela.token })).corpo.caminho)).texto.replace(/\r\n /g, '');
  assert.ok(evento(`viagem-${viagem}`, deEla, ela));
  assert.ok(evento(`prazo-${dela}`, deEla, ela) && evento(`vencimento-${lci}`, deEla, ela));
  assert.ok(!deEla.includes('CDB do banco'));
  // desligar
  assert.equal((await a.api('DELETE', '/agenda', { token: ele.token })).status, 200);
  assert.equal((await ics(novo)).status, 404);
  assert.deepEqual((await a.api('GET', '/agenda', { token: ele.token })).corpo, { ativa: false });
});

test('desafio das 52 semanas: precisa de 52 casas, e cada semana guardada vira aporte com o número da semana', async () => {
  const semanas = Array.from({ length: 52 }, (_, i) => (i + 1) * 100);
  assert.equal((await a.api('POST', '/cartelas', { token: ele.token, corpo: { valores: semanas.slice(0, 10), tipo: 'semanas' } })).status, 400);
  const r = await a.api('POST', '/cartelas', { token: ele.token, corpo: { valores: semanas, tipo: 'semanas' } });
  assert.equal(r.status, 201, r.texto);
  const casa = await a.api('POST', `/cartelas/${r.corpo.id}/casas/2`, { token: ela.token, corpo: {} });
  assert.equal(casa.status, 201, casa.texto);
  const d = await dados(ele);
  const c = d.cartelas.find((x) => x.id === r.corpo.id);
  assert.equal(c.tipo, 'semanas');
  const mov = d.movimentos.find((m) => m.id === casa.corpo.movimento_id);
  assert.equal(mov.valor_centavos, 300);
  assert.equal(mov.obs, '52 semanas: semana 3');
  // a cartela da viagem continua sendo 'cartela'
  const v = await a.api('POST', '/cartelas', { token: ele.token, corpo: { valores: [500, 1000] } });
  assert.equal((await dados(ele)).cartelas.find((x) => x.id === v.corpo.id).tipo, 'cartela');
});
test('meta secreta: a outra pessoa só sabe que existe, sem nome, valor, prazo, foto nem compras', async () => {
  const id = await metaNova(ele, { nome: 'Presente dela', dono: 'eu', secreta: true, ocasiao: 'aniv:2:2027' });
  const minha = await metaDe(id, ele);
  assert.equal(minha.secreta, true);
  assert.equal(minha.ocasiao, 'aniv:2:2027');
  const dela = await dados(ela);
  assert.equal(dela.metas.find((m) => m.id === id), undefined);
  assert.deepEqual(dela.metas_secretas.find((m) => m.id === id), { id, dono: String(ele.pessoa.id) });
  assert.ok(!JSON.stringify(dela).includes('Presente dela'));
  assert.equal((await a.api('GET', `/metas/${id}/foto`, { token: ela.token })).status, 404);
  assert.equal((await a.api('PUT', `/metas/${id}`, { token: ela.token, corpo: { nome: 'x', alvo_centavos: 100, prazo: mesBR() } })).status, 403);
  // meta do casal nunca é secreta
  const casal = await metaNova(ele, { nome: 'Do casal', secreta: true });
  assert.equal((await metaDe(casal, ela)).secreta, false);
  // revelar: os dois veem
  const r = await a.api('PUT', `/metas/${id}`, { token: ele.token, corpo: { nome: 'Presente dela', alvo_centavos: 100_000_00, prazo: somarMeses(mesBR(), 12), dono: 'eu', secreta: false } });
  assert.equal(r.status, 200, r.texto);
  assert.equal((await metaDe(id, ela)).nome, 'Presente dela');
});

test('meta secreta: compra não conta o que é, sai só de quem prepara, e desejo e meta do casal não viram segredo', async () => {
  const id = await metaNova(ele, { nome: 'Anel', dono: 'eu', secreta: true });
  const compra = (corpo) => a.api('POST', '/compras', {
    token: ele.token,
    corpo: { meta_id: id, item: 'outro', descricao: 'Anel de prata', data: hojeBR(), valor: 300, valor_brl_centavos: 300_00, origem: 'fundo', ...corpo },
  });
  // a surpresa não tira dinheiro da outra pessoa, nem diz que ela pagou
  assert.equal((await compra({ saques: [{ pessoa_id: ela.pessoa.id, valor_centavos: 300_00 }] })).status, 400);
  assert.equal((await compra({ origem: 'fora', pago_por: ela.pessoa.id })).status, 400);
  const r = await compra({ saques: [{ pessoa_id: ele.pessoa.id, valor_centavos: 300_00 }] });
  assert.equal(r.status, 201, r.texto);
  const dela = await dados(ela);
  assert.ok(!JSON.stringify(dela).includes('Anel'), 'o extrato não conta o que é');
  assert.ok(dela.movimentos.some((m) => m.origem === 'compra' && m.obs === 'Compra' && m.pessoa_id === ele.pessoa.id));

  // a lista de desejos é dos dois: não aponta para uma surpresa
  const w = await a.api('POST', '/desejos', { token: ele.token, corpo: { titulo: 'Jantar fora' } });
  assert.equal((await a.api('PUT', `/desejos/${w.corpo.id}`, { token: ele.token, corpo: { meta_id: id } })).status, 400);

  // uma meta que já existia vira secreta: as compras antigas perdem a descrição e o desejo ligado a ela se solta
  const outra = await metaNova(ele, { nome: 'Relógio', dono: 'eu' });
  assert.equal((await a.api('POST', '/compras', {
    token: ele.token,
    corpo: { meta_id: outra, item: 'outro', descricao: 'Relógio dourado', data: hojeBR(), valor: 100, valor_brl_centavos: 100_00, origem: 'fundo',
      saques: [{ pessoa_id: ele.pessoa.id, valor_centavos: 100_00 }] },
  })).status, 201);
  assert.equal((await a.api('PUT', `/desejos/${w.corpo.id}`, { token: ele.token, corpo: { meta_id: outra } })).status, 200);
  const virou = await a.api('PUT', `/metas/${outra}`, { token: ele.token, corpo: { nome: 'Relógio', alvo_centavos: 100_000_00, prazo: somarMeses(mesBR(), 12), dono: 'eu', secreta: true } });
  assert.equal(virou.status, 200, virou.texto);
  const depois = await dados(ela);
  assert.ok(!JSON.stringify(depois).includes('Relógio'));
  assert.equal(depois.desejos.find((x) => x.id === w.corpo.id).meta_id, null);
  assert.equal((await dados(ele)).desejos.find((x) => x.id === w.corpo.id).meta_id, null, 'solto também para quem criou');

  // meta do casal não some do outro celular
  const casal = await metaNova(ele, { nome: 'Viagem dos dois' });
  const r2 = await a.api('PUT', `/metas/${casal}`, { token: ele.token, corpo: { nome: 'Viagem dos dois', alvo_centavos: 100_000_00, prazo: somarMeses(mesBR(), 12), dono: 'eu', secreta: true } });
  assert.equal(r2.status, 400);
  assert.ok(await metaDe(casal, ela));
});

test('cor, apelido e datas: cada um escolhe a própria cor, o apelido é a outra pessoa que dá', async () => {
  assert.equal((await a.api('PUT', '/me', { token: ele.token, corpo: { cor: 'roxo', aniversario: '02-29' } })).status, 200);
  assert.equal((await a.api('PUT', '/me', { token: ela.token, corpo: { cor: 'roxo' } })).status, 409, 'cor repetida');
  assert.equal((await a.api('PUT', '/me', { token: ela.token, corpo: { cor: 'neon' } })).status, 400);
  assert.equal((await a.api('PUT', '/me', { token: ela.token, corpo: { aniversario: '02-30' } })).status, 400);
  assert.equal((await a.api('PUT', `/pessoas/${ele.pessoa.id}/apelido`, { token: ele.token, corpo: { apelido: 'Eu mesmo' } })).status, 403);
  assert.equal((await a.api('PUT', `/pessoas/${ele.pessoa.id}/apelido`, { token: ela.token, corpo: { apelido: 'Mozão' } })).status, 200);
  const p = (await dados(ela)).pessoas.find((x) => x.id === ele.pessoa.id);
  assert.deepEqual([p.cor, p.apelido, p.aniversario], ['roxo', 'Mozão', '02-29']);
  assert.equal((await a.api('PUT', '/config/namoro', { token: ela.token, corpo: { data: '2099-01-01' } })).status, 400);
  assert.equal((await a.api('PUT', '/config/namoro', { token: ela.token, corpo: { data: '2024-06-12' } })).status, 200);
  assert.equal((await dados(ele)).config.namoro, '2024-06-12');
});

test('lista de desejos: quem anota já curte, e com as duas curtidas pode virar meta', async () => {
  const r = await a.api('POST', '/desejos', { token: ela.token, corpo: { titulo: 'Show juntos', preco_centavos: 80000, link: 'https://exemplo.com/show' } });
  assert.equal(r.status, 201, r.texto);
  assert.equal((await a.api('POST', '/desejos', { token: ela.token, corpo: { titulo: 'x', link: 'javascript:alert(1)' } })).status, 400);
  assert.equal((await a.api('POST', `/desejos/${r.corpo.id}/curtir`, { token: ele.token })).status, 200);
  let w = (await dados(ele)).desejos.find((x) => x.id === r.corpo.id);
  assert.deepEqual(w.curtidas.sort(), [ele.pessoa.id, ela.pessoa.id].sort());
  const meta = await metaNova(ele, { nome: 'Show juntos' });
  assert.equal((await a.api('PUT', `/desejos/${r.corpo.id}`, { token: ele.token, corpo: { meta_id: meta } })).status, 200);
  w = (await dados(ela)).desejos.find((x) => x.id === r.corpo.id);
  assert.equal(w.meta_id, meta);
  assert.equal(w.titulo, 'Show juntos');
  assert.equal((await a.api('DELETE', `/desejos/${r.corpo.id}/curtir`, { token: ele.token })).status, 200);
  assert.deepEqual((await dados(ele)).desejos.find((x) => x.id === r.corpo.id).curtidas, [ela.pessoa.id]);
});

test('carinho no aporte: só no da outra pessoa, e o aviso do celular diz quem e o emoji, sem valores', async () => {
  const mov = await a.api('POST', '/movimentos', { token: ela.token, corpo: { tipo: 'aporte', data: hojeBR(), valor_centavos: 12345 } });
  assert.equal(mov.status, 201, mov.texto);
  const id = mov.corpo.id;
  assert.equal((await a.api('PUT', `/movimentos/${id}/reacao`, { token: ela.token, corpo: { emoji: '💜' } })).status, 403, 'no próprio aporte');
  assert.equal((await a.api('PUT', `/movimentos/${id}/reacao`, { token: ele.token, corpo: { emoji: '🍕' } })).status, 400);
  assert.equal((await a.api('PUT', `/movimentos/${id}/reacao`, { token: ele.token, corpo: { emoji: '💜' } })).status, 200);
  assert.deepEqual((await dados(ela)).reacoes.filter((r) => r.movimento_id === id).map((r) => [r.pessoa_id, r.emoji]), [[ele.pessoa.id, '💜']]);

  const link = (quem) => a.api('POST', '/avisos', { token: quem.token });
  const deEle = (await link(ele)).corpo.caminho, deEla = (await link(ela)).corpo.caminho;
  const avEle = await a.api('GET', deEle);
  assert.equal(avEle.status, 200, avEle.texto);
  assert.ok(avEle.corpo.aportes.some((x) => x.id === id && x.pessoa_id === ela.pessoa.id));
  assert.ok(!avEle.texto.includes('12345'), 'sem valores');
  const avEla = await a.api('GET', deEla);
  assert.ok(avEla.corpo.reacoes.some((x) => x.movimento_id === id && x.emoji === '💜'));
  assert.equal(avEla.corpo.pessoas[ele.pessoa.id], 'Mozão', 'o nome que ela vê é o apelido que deu');
  // link novo derruba o antigo; tirar o carinho
  await link(ele);
  assert.equal((await a.api('GET', deEle)).status, 404);
  assert.equal((await a.api('DELETE', `/movimentos/${id}/reacao`, { token: ele.token })).status, 200);
  assert.equal((await dados(ela)).reacoes.filter((r) => r.movimento_id === id).length, 0);
});

test('surpresa de aniversário se revela sozinha no dia, e revelar na mão guarda o dia da revelação', async () => {
  const hoje = hojeBR(), ano = Number(hoje.slice(0, 4));
  assert.equal((await a.api('PUT', '/me', { token: ela.token, corpo: { aniversario: hoje.slice(5) } })).status, 200);
  const hojeMesmo = await metaNova(ele, { nome: 'Colar', dono: 'eu', secreta: true, ocasiao: `aniv:${ela.pessoa.id}:${ano}` });
  const anoQueVem = await metaNova(ele, { nome: 'Bolsa', dono: 'eu', secreta: true, ocasiao: `aniv:${ela.pessoa.id}:${ano + 1}` });
  const semData = await metaNova(ele, { nome: 'Perfume', dono: 'eu', secreta: true });
  const dela = await dados(ela);
  const revelada = dela.metas.find((m) => m.id === hojeMesmo);
  assert.ok(revelada, 'no dia do aniversário ela vê a meta');
  assert.equal(revelada.secreta, false);
  assert.equal(revelada.revelada_em, hoje);
  assert.ok(dela.metas_secretas.some((m) => m.id === anoQueVem), 'a do ano que vem continua secreta');
  assert.ok(dela.metas_secretas.some((m) => m.id === semData), 'sem data, só revela na mão');
  // revelar na mão
  const r = await a.api('PUT', `/metas/${semData}`, { token: ele.token, corpo: { nome: 'Perfume', alvo_centavos: 100_000_00, prazo: somarMeses(mesBR(), 12), dono: 'eu', secreta: false } });
  assert.equal(r.status, 200, r.texto);
  assert.equal((await metaDe(semData, ela)).revelada_em, hoje);
  // editar depois não muda o dia da revelação
  await a.db.prepare("UPDATE metas SET revelada_em = '2026-01-02' WHERE id = ?").bind(semData).run();
  await a.api('PUT', `/metas/${semData}`, { token: ele.token, corpo: { nome: 'Perfume caro', alvo_centavos: 100_000_00, prazo: somarMeses(mesBR(), 12), dono: 'eu' } });
  assert.equal((await metaDe(semData, ela)).revelada_em, '2026-01-02');
});

test('preço do desejo guarda o dia: muda quando o preço muda ou quando alguém confere', async () => {
  const w = (await a.api('POST', '/desejos', { token: ela.token, corpo: { titulo: 'Bicicleta', preco_centavos: 900_00 } })).corpo.id;
  const doDesejo = async () => (await dados(ele)).desejos.find((x) => x.id === w);
  assert.equal((await doDesejo()).preco_em, hojeBR());
  await a.db.prepare("UPDATE desejos SET preco_em = '2026-01-10' WHERE id = ?").bind(w).run();
  // mudar só o nome (o app manda o mesmo preço) não mexe no dia
  await a.api('PUT', `/desejos/${w}`, { token: ele.token, corpo: { titulo: 'Bicicleta aro 29', preco_centavos: 900_00 } });
  assert.equal((await doDesejo()).preco_em, '2026-01-10');
  // conferiu e continua igual
  await a.api('PUT', `/desejos/${w}`, { token: ele.token, corpo: { preco_centavos: 900_00, preco_conferido: true } });
  assert.equal((await doDesejo()).preco_em, hojeBR());
  // sem preço, sem dia
  await a.api('PUT', `/desejos/${w}`, { token: ele.token, corpo: { preco_centavos: null } });
  assert.equal((await doDesejo()).preco_em, null);
});
