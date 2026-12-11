// Dicas do país da viagem: gorjeta, tomadas, dinheiro, frases, emergência e documentos. Funcionam sem internet.

import 'package:material_ui/material_ui.dart';

import '../country_tips.dart';
import '../currency.dart';
import '../theme.dart';
import '../widgets.dart';

/// "Dicas do Chile", "Dicas da Argentina", "Dicas dos Estados Unidos".
String tipsTitle(String country) => 'Dicas ${countryWith('de', country)}';

void openTips(BuildContext context, String country) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(tipsTitle(country))),
        body: ListView(padding: const EdgeInsets.only(top: 4, bottom: 32), children: [CountryTipsCard(country, startOpen: true)]),
      ),
    ));

/// Cartão com as dicas do país, um assunto por linha (toque para abrir).
class CountryTipsCard extends StatelessWidget {
  final String country;
  final bool startOpen;
  const CountryTipsCard(this.country, {super.key, this.startOpen = false});

  @override
  Widget build(BuildContext context) {
    final tips = countryTips[country];
    if (tips == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final muted = Palette.muted(context);
    Widget text(String s) => Text(s, style: t.bodyMedium?.copyWith(height: 1.4));
    final sections = <(IconData, String, Widget)>[
      (Icons.room_service_outlined, 'Gorjeta', text(tips.tipping)),
      (Icons.power_outlined, 'Tomadas', text(tips.plugs)),
      (Icons.payments_outlined, 'Dinheiro', text(tips.money)),
      (
        Icons.translate,
        'Frases úteis',
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (phrase, meaning) in tips.phrases)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(phrase, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(meaning, style: t.bodySmall?.copyWith(color: muted)),
              ]),
            ),
        ]),
      ),
      (Icons.local_hospital_outlined, 'Emergência', text(tips.emergency)),
      (Icons.badge_outlined, 'Documentos', text(tips.documents)),
      if (tips.goodToKnow.isNotEmpty)
        (
          Icons.lightbulb_outline,
          'Bom saber',
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final g in tips.goodToKnow)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('•  ', style: t.bodyMedium),
                  Expanded(child: text(g)),
                ]),
              ),
          ]),
        ),
    ];
    return SectionCard(
      title: '${flagOf(country)}  ${tipsTitle(country)}',
      trailing: Text('sem internet', style: t.labelSmall?.copyWith(color: muted)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (icon, title, body) in sections)
          ExpansionTile(
            leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
            title: Text(title, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
            initiallyExpanded: startOpen,
            tilePadding: EdgeInsets.zero,
            shape: const Border(),
            collapsedShape: const Border(),
            childrenPadding: const EdgeInsets.only(left: 40, bottom: 12),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [body],
          ),
        const SizedBox(height: 8),
        Text('Dicas gerais, guardadas no app. Regras de entrada mudam: confira no site do Itamaraty antes de viajar.',
            style: t.bodySmall?.copyWith(color: muted)),
      ]),
    );
  }
}
