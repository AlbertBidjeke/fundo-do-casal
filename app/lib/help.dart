// Explicações de 1 minuto: textos fixos, escritos uma vez, sem IA.
// Revisados em 09/12/2026 com o comunicado oficial do Tesouro Reserva (B3, 11/05/2026).

import 'package:material_ui/material_ui.dart';

enum Topic { tesouroReserva, fatia, valeHojeVsLiquido, imposto, rendeu, estimado, meta, simulador, sequencia, cotacoes, outrosInvestimentos, planoCambio }

const helpRevisado = '09/12/2026';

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
    'Estimado × confirmado',
    'Quando um aporte é registrado pelo app, o valor é calculado pela Selic e fica marcado como estimado. O valor exato é '
        'o que aparece no app do banco. Numa próxima versão, a conferência com o extrato da B3 vai trocar o status para confirmado.'
  ),
  Topic.meta: (
    'Como a meta é calculada',
    'O app soma quanto vale hoje o que conta para a meta e calcula quanto aportar por mês para chegar no prazo, contando que '
        'o dinheiro continue rendendo a Selic do último mês. "No ritmo" quer dizer que vocês estão onde deveriam estar nesta data.'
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
