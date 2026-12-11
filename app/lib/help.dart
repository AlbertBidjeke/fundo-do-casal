// Explicações de 1 minuto: textos fixos, escritos uma vez, sem IA.
// Revisados em 09/12/2026 com o comunicado oficial do Tesouro Reserva (B3, 11/05/2026).

import 'package:material_ui/material_ui.dart';

enum Topic {
  tesouroReserva,
  fatia,
  valeHojeVsLiquido,
  imposto,
  rendeu,
  estimado,
  meta,
  simulador,
  sequencia,
  cotacoes,
  outrosInvestimentos,
  planoCambio,
  pedacos,
  divisao,
  programado,
  diaUtil,
  cartela,
}

const helpRevisado = '11/12/2026';

const _texts = <Topic, (String, String)>{
  Topic.tesouroReserva: (
    'Tesouro Reserva',
    'É um título do governo feito para reserva de emergência. Rende a Selic, a taxa básica de juros, e pode ser '
        'resgatado a qualquer hora, todos os dias, via Pix. O preço não oscila: o valor só cresce com a Selic, a partir '
        'do primeiro dia útil depois da aplicação. Fica guardado no CPF de quem comprou, no banco de cada um.'
  ),
  Topic.fatia: (
    'Valor da fatia',
    'O fundo do casal começa com a fatia valendo R\$ 1,00. Cada aporte compra fatias pelo valor do dia. Se a fatia está '
        'em R\$ 1,07, cada R\$ 1 que vocês colocaram virou R\$ 1,07. Assim a divisão é justa mesmo quando cada um aporta '
        'em datas ou valores diferentes.'
  ),
  Topic.valeHojeVsLiquido: (
    'Quanto vale hoje × se sacar hoje, recebe',
    '"Quanto vale hoje" é o valor bruto, com todo o rendimento. "Se sacar hoje, recebe" já desconta o imposto de renda '
        'sobre o rendimento e, nos primeiros 30 dias, o IOF. O dinheiro aplicado em si nunca paga imposto: só o que ele rendeu.'
  ),
  Topic.imposto: (
    'Imposto que diminui com o tempo',
    'O imposto de renda incide só sobre o rendimento e cai com o tempo de cada aporte: 22,5% até 6 meses, 20% até 1 ano, '
        '17,5% até 2 anos e 15% depois disso. Cada aporte conta o seu próprio tempo. Nos primeiros 30 dias também há IOF, '
        'que zera no 30º dia. O banco desconta tudo automaticamente no resgate.'
  ),
  Topic.rendeu: (
    'Quanto rendeu',
    'É a diferença entre quanto vale hoje e quanto vocês colocaram do próprio bolso. O percentual mostra quanto o dinheiro '
        'cresceu em relação ao que foi aportado. Os valores são calculados com a Selic oficial do Banco Central.'
  ),
  Topic.estimado: (
    'Estimado, confirmado e a confirmar',
    'Todo aporte registrado no app fica como estimado: o valor de hoje é calculado com a Selic oficial e pode ter centavos de '
        'diferença do app do banco. Quando vocês importam o extrato da B3 (em Ajustes > Importar extratos), o app confere cada '
        'aporte e ele passa a confirmado, com a data e o valor do extrato. "A confirmar" é o aporte programado que o app registrou '
        'sozinho no dia: confira no banco e toque em Confirmar, ou em "Não saiu" se a compra não aconteceu. Importar o extrato '
        'também confirma.'
  ),
  Topic.meta: (
    'Como a meta é calculada',
    'O app soma quanto vale hoje o que conta para a meta e calcula quanto aportar por mês para chegar no prazo, contando que '
        'o dinheiro continue rendendo a Selic do último mês. "No ritmo" quer dizer que vocês estão onde deveriam estar nesta data. '
        'Meta sem prazo não pede um tanto por mês: o cartão mostra quando ela chega no ritmo dos últimos 3 meses. Pausar a meta '
        '(em Editar) deixa ela com o que já tem até o mês em que volta: nesse tempo ela sai do combinado e o dinheiro novo vai '
        'para as outras metas.'
  ),
  Topic.simulador: (
    'Simulador "e se"',
    'Mexa nos valores e veja quando cada meta seria atingida. A conta usa o rendimento do último mês e é só uma simulação: '
        'nada muda nos seus registros. Se gostar de um valor, use "Usar esse valor" para ele virar o botão rápido do lembrete.'
  ),
  Topic.sequencia: (
    'Meses seguidos',
    'Conta quantos meses seguidos tiveram pelo menos um aporte. No casal, conta os meses em que os dois aportaram. '
        'Um mês registrado como "Este mês não deu" interrompe a sequência, sem problema: é só recomeçar.'
  ),
  Topic.cotacoes: (
    'Abaixo da média',
    'O app compara a cotação de agora com a média dos últimos 12 meses. Abaixo da média quer dizer que a moeda está '
        'mais barata que o normal do último ano: um bom momento para comprar aos poucos. Não é garantia de que não vai '
        'cair mais. A cotação mostrada é a comercial; na Wise ou no cartão sai um pouco mais cara por causa da taxa e do IOF.'
  ),
  Topic.outrosInvestimentos: (
    'Outros investimentos',
    'Para ver tudo somado, além do Tesouro Reserva. Tesouro Selic, CDB/LCI/LCA (% do CDI) e prefixados são calculados pelo app '
        'com a Selic oficial: o CDI fica cerca de 0,1 ponto ao ano abaixo da Selic, e o prefixado aparece pelo valor na curva, sem a '
        'oscilação de mercado. Moeda guardada vale a quantidade × a cotação de hoje. Ações, fundos, previdência e Tesouro IPCA+ entram '
        'como "Outro": o app não busca esses preços, então você atualiza o valor de vez em quando. Cada investimento fica no nome de quem '
        'cadastrou; os dois veem, só o dono altera. Um investimento pode contar para uma meta.'
  ),
  Topic.planoCambio: (
    'Plano de câmbio',
    'Em vez de trocar tudo de uma vez, vocês compram um pouco por mês. Assim o preço médio fica perto da média do período e ninguém '
        'precisa acertar o melhor dia. O app divide o que falta pelos meses que restam e o celular lembra no dia escolhido. Cada compra '
        'registrada como "Moeda comprada" na viagem conta para o plano.'
  ),
  Topic.pedacos: (
    'A viagem em pedaços',
    'O orçamento da viagem vira pedaços: passagens, noites, refeições, dias de passeio e a folga para imprevistos. O que vocês já '
        'compraram pinta os pedaços do próprio grupo. O dinheiro guardado e a moeda já trocada pintam o resto, nesta ordem: passagens, '
        'hospedagem, comida, passeios e folga. Se uma compra sair mais cara que o previsto, a diferença não pinta outros pedaços.'
  ),
  Topic.divisao: (
    'Divisão do fundo entre as metas',
    'O fundo é um só, mas cada meta conta só com a parte dela: assim o mesmo dinheiro não aparece em duas metas. Por ordem, o '
        'dinheiro enche a primeira meta; quando ela tem tudo o que precisa, o resto vai para a próxima. Por porcentagem, cada meta '
        'fica com uma parte do fundo, e o que uma meta não precisa vai para as outras. Meta de uma pessoa só usa o dinheiro dessa '
        'pessoa; meta do casal usa o dos dois, na proporção do que cada um tem. Compras já feitas para a meta e outros investimentos '
        'marcados para ela contam à parte. Mudar a divisão não move dinheiro nenhum: só muda a conta de cada meta.'
  ),
  Topic.programado: (
    'Aporte programado',
    'Se a compra do Tesouro Reserva está programada no banco, conte ao app o valor e o dia. No dia, ele registra o aporte sozinho, '
        'marcado como "a confirmar", e avisa na sua tela. Confira no app do banco: se saiu, toque em Confirmar; se não saiu, toque '
        'em "Não saiu" e o registro é apagado. Importar o extrato da B3 também confirma. Um marco que esse aporte fizer bater só é '
        'comemorado depois da confirmação. O app não mexe no seu banco: ele só anota o que o banco já faz.'
  ),
  Topic.diaUtil: (
    'Lembrete no dia útil',
    'Para quem recebe no 5º dia útil (ou no último), o lembrete acompanha o calendário: pula sábados, domingos e os feriados '
        'nacionais, inclusive Carnaval, Sexta-feira Santa e Corpus Christi. As datas são calculadas no próprio celular. Feriados só '
        'da sua cidade ou do seu estado não entram na conta.'
  ),
  Topic.cartela: (
    'Cartela da viagem',
    'Um jeito divertido de juntar um extra: a cartela tem casas de R\$ 5 a R\$ 50 que somam o valor escolhido. Cada aporte extra '
        'risca uma casa do mesmo valor, e tocar numa casa livre registra o aporte e já risca. Sem ideia de quanto pôr hoje? Toque '
        'em Sortear. Se um aporte que riscou uma casa for apagado, a casa volta a ficar livre.'
  ),
};

/// Botão "?" que abre o cartão de explicação.
class HelpButton extends StatelessWidget {
  final Topic topic;
  final String? example;
  final Color? color;
  const HelpButton(this.topic, {super.key, this.example, this.color});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(Icons.help_outline, size: 18, color: color),
      visualDensity: VisualDensity.compact,
      tooltip: 'O que é isso?',
      onPressed: () => showHelp(context, topic, example: example),
    );
  }
}

void showHelp(BuildContext context, Topic topic, {String? example}) {
  final (title, text) = _texts[topic]!;
  final t = Theme.of(context).textTheme;
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: t.titleLarge),
            const SizedBox(height: 12),
            Text(text, style: t.bodyLarge),
            if (example != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Theme.of(ctx).colorScheme.secondaryContainer, borderRadius: BorderRadius.circular(12)),
                child: Text(example, style: t.bodyMedium),
              ),
            ],
            const SizedBox(height: 12),
            Text('Texto revisado em $helpRevisado', style: t.bodySmall),
          ],
        ),
      ),
    ),
  );
}
