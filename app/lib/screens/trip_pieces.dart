// Cartão "A viagem em pedaços": passagens, noites, refeições, dias de passeio e a folga,
// em ícones que ganham cor conforme o dinheiro entra.

import 'package:material_ui/material_ui.dart';

import '../currency.dart';
import '../format.dart';
import '../help.dart';
import '../pieces.dart';
import '../theme.dart';
import '../trip.dart';
import '../widgets.dart';

const _icons = <PieceKind, IconData>{
  PieceKind.flights: Icons.flight,
  PieceKind.lodging: Icons.hotel,
  PieceKind.food: Icons.restaurant,
  PieceKind.tours: Icons.hiking,
  PieceKind.margin: Icons.beach_access,
};

class TripPiecesCard extends StatelessWidget {
  final TripStatus trip;
  final TripPieces pieces;
  const TripPiecesCard(this.trip, this.pieces, {super.key});

  @override
  Widget build(BuildContext context) {
    final next = pieces.next;
    final String text;
    if (next == null) {
      text = 'Tudo coberto: o que vocês já pagaram e guardaram paga a viagem inteira, com folga.';
    } else {
      final value = inCurrency(trip.toView(next.missing), trip.view);
      text = 'Próximo pedaço: ${next.group.nth(next.n)}.${discreet.value ? '' : ' Faltam $value.'}';
    }
    return SectionCard(
      title: 'A viagem em pedaços',
      trailing: const HelpButton(Topic.pedacos),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final g in pieces.groups) _GroupRow(g),
        const SizedBox(height: 10),
        next == null
            ? InfoBox(Icons.celebration_outlined, text, color: Palette.gain(context))
            : InfoBox(Icons.flag_outlined, text),
      ]),
    );
  }
}

/// Um grupo: o nome, quantos pedaços já estão cobertos (ou "pago") e os ícones.
class _GroupRow extends StatelessWidget {
  final PieceGroup g;
  const _GroupRow(this.g);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final gain = Palette.gain(context), muted = Palette.muted(context);
    final off = muted.withValues(alpha: 0.35);
    final icon = _icons[g.kind]!;
    // os ícones se pintam ao abrir a tela e quando entra dinheiro (sem animação, se o celular pedir)
    final duration = MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 900);
    return Semantics(
      label: '${g.label}: ${g.bought ? 'pago' : g.countText}',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(g.label, style: t.bodyMedium)),
              if (g.bought) ...[
                Icon(Icons.check_circle, size: 16, color: gain),
                const SizedBox(width: 4),
                Text('pago', style: t.labelMedium?.copyWith(color: gain, fontWeight: FontWeight.w600)),
              ] else
                Text(g.countText, style: numStyle(t.labelMedium, weight: FontWeight.w600, color: g.full ? gain : muted)),
            ]),
            const SizedBox(height: 6),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: g.done),
              duration: duration,
              curve: Curves.easeOutCubic,
              builder: (context, at, _) => Wrap(spacing: 3, runSpacing: 3, children: [
                for (final f in g.fills(at)) _Piece(icon, f, gain, off),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Um ícone pintado da esquerda para a direita até [fill] (0 a 1).
class _Piece extends StatelessWidget {
  final IconData icon;
  final double fill;
  final Color on, off;
  const _Piece(this.icon, this.fill, this.on, this.off);

  static const _size = 20.0;

  @override
  Widget build(BuildContext context) {
    if (fill <= 0) return Icon(icon, size: _size, color: off);
    if (fill >= 1) return Icon(icon, size: _size, color: on);
    return Stack(children: [
      Icon(icon, size: _size, color: off),
      ClipRect(
        child: Align(alignment: Alignment.centerLeft, widthFactor: fill, child: Icon(icon, size: _size, color: on)),
      ),
    ]);
  }
}
