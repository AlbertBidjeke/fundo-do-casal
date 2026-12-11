// Viagem mais próxima: país, moeda local e uma cópia guardada no celular (conversor e dicas sem internet).

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Color, HSLColor;
import 'package:shared_preferences/shared_preferences.dart';

import 'calc.dart';
import 'currency.dart';
import 'model.dart';
import 'plan.dart';

/// Dia da ida: a data marcada ou o último dia do mês do prazo.
String tripStart(Goal g) {
  if (g.tripDate != null) return g.tripDate!;
  final dl = g.deadline ?? noDeadline; // sem prazo: bem longe
  final y = int.parse(dl.substring(0, 4)), m = int.parse(dl.substring(5, 7));
  return isoDate(DateTime.utc(y, m + 1, 0));
}

/// País da viagem: a bandeira escolhida ou o da moeda da meta (null se for no Brasil).
String? tripCountry(Goal g) {
  final c = g.country ?? (g.currency == 'BRL' ? null : currencyOf(g.currency)?.countryCode);
  return c == 'BR' ? null : c;
}

/// Moeda usada no país da viagem (o peso, no Chile), mesmo que a meta seja planejada em dólar.
String? localCurrency(Goal g) {
  final c = tripCountry(g);
  if (c == null) return null;
  return countryOf(c)?.code ?? (g.currency == 'BRL' ? null : g.currency);
}

/// A viagem para o exterior mais próxima que ainda não acabou (ida + noites do orçamento), ou null.
Goal? nextTrip(AppData d) {
  Goal? best;
  var bestDays = 1 << 30;
  for (final g in d.goals) {
    if (!isAbroad(g)) continue;
    final days = daysBetween(d.today, tripStart(g));
    if (days + (g.budget?.nights ?? 7) < 0) continue; // já voltaram
    if (days < bestDays) {
      best = g;
      bestDays = days;
    }
  }
  return best;
}

/* ------------------------------------------------------------------ clima de viagem: as cores do destino */

/// Cores da bandeira de cada destino, na ordem das faixas. [seed] é a que vira a cor do app.
class FlagColors {
  final Color seed;
  final List<Color> stripes;
  const FlagColors(this.seed, this.stripes);
}

const flagColors = <String, FlagColors>{
  'CL': FlagColors(Color(0xFF0039A6), [Color(0xFF0039A6), Color(0xFFFFFFFF), Color(0xFFD52B1E)]),
  'AR': FlagColors(Color(0xFF74ACDF), [Color(0xFF74ACDF), Color(0xFFFFFFFF), Color(0xFFF6B40E), Color(0xFFFFFFFF), Color(0xFF74ACDF)]),
  'UY': FlagColors(Color(0xFF0038A8), [Color(0xFFFFFFFF), Color(0xFF0038A8), Color(0xFFFCD116), Color(0xFF0038A8), Color(0xFFFFFFFF)]),
  'PY': FlagColors(Color(0xFF0038A8), [Color(0xFFD52B1E), Color(0xFFFFFFFF), Color(0xFF0038A8)]),
  'BO': FlagColors(Color(0xFF007934), [Color(0xFFD52B1E), Color(0xFFF9E300), Color(0xFF007934)]),
  'PE': FlagColors(Color(0xFFD91023), [Color(0xFFD91023), Color(0xFFFFFFFF), Color(0xFFD91023)]),
  'CO': FlagColors(Color(0xFF003893), [Color(0xFFFCD116), Color(0xFFFCD116), Color(0xFF003893), Color(0xFFCE1126)]),
  'US': FlagColors(Color(0xFF3C3B6E), [Color(0xFF3C3B6E), Color(0xFFFFFFFF), Color(0xFFB22234)]),
  'EU': FlagColors(Color(0xFF003399), [Color(0xFF003399), Color(0xFFFFCC00), Color(0xFF003399)]),
};

/// Degradê do cartão da viagem com as cores da bandeira (sem o branco), escurecidas até o texto branco
/// ficar bem legível (contraste de pelo menos 5:1; o amarelo vira um dourado escuro).
List<Color>? flagGradient(String country) {
  final f = flagColors[country];
  if (f == null) return null;
  final out = <Color>[];
  for (final c in f.stripes) {
    var hsl = HSLColor.fromColor(c);
    if (hsl.saturation < 0.15) continue; // o branco da bandeira
    if (hsl.lightness > 0.45) hsl = hsl.withLightness(0.45);
    var dark = hsl.toColor();
    while (dark.computeLuminance() > 0.16 && hsl.lightness > 0.05) {
      hsl = hsl.withLightness(hsl.lightness - 0.01);
      dark = hsl.toColor();
    }
    if (!out.contains(dark) && out.length < 3) out.add(dark);
  }
  if (out.isEmpty) return null;
  if (out.length == 1) out.add(HSLColor.fromColor(out.first).withLightness(0.18).toColor());
  return out;
}

/// Quando o app fica com as cores do destino: perto da viagem (30 dias antes até a volta), sempre que houver viagem, ou nunca.
enum DestinationMode { auto, always, never }

const destinationPrefKey = 'cores_destino';
final destinationMode = ValueNotifier<DestinationMode>(DestinationMode.auto);

/// O destino que está colorindo o app agora (null: as cores normais).
class Destination {
  final String country;
  final FlagColors colors;
  final int daysLeft; // dias até a ida (negativo: já estão viajando)
  const Destination(this.country, this.colors, this.daysLeft);
}

final destination = ValueNotifier<Destination?>(null);

/// Recalcula o clima de viagem com os dados novos (ou com o modo trocado nos ajustes).
void updateDestination(AppData? d) {
  Destination? next;
  final g = d == null ? null : nextTrip(d);
  final country = g == null ? null : tripCountry(g);
  final colors = country == null ? null : flagColors[country];
  if (d != null && g != null && country != null && colors != null && destinationMode.value != DestinationMode.never) {
    final days = daysBetween(d.today, tripStart(g));
    final near = days <= 30 && days + (g.budget?.nights ?? 7) >= 0;
    if (near || destinationMode.value == DestinationMode.always) next = Destination(country, colors, days);
  }
  final now = destination.value;
  if (now?.country != next?.country || now?.daysLeft != next?.daysLeft) destination.value = next;
}

/* ------------------------------------------------------------------ cópia para usar sem internet */

const _offlineKey = 'copia_sem_internet';

/// O que fica guardado no celular: as últimas cotações (e de quando são) e o destino da próxima viagem.
class OfflineCopy {
  final Map<String, double> rates;
  final DateTime? ratesAt;
  final String? country, currency;
  const OfflineCopy(this.rates, this.ratesAt, this.country, this.currency);

  static Future<OfflineCopy?> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_offlineKey);
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return OfflineCopy(
        {for (final e in ((j['cotacoes'] as Map?) ?? const {}).entries) '${e.key}': (e.value as num).toDouble()},
        DateTime.tryParse('${j['cotacoes_em']}'),
        j['pais'] as String?,
        j['moeda'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _save() async => (await SharedPreferences.getInstance()).setString(
        _offlineKey,
        jsonEncode({'cotacoes': rates, 'cotacoes_em': ratesAt?.toIso8601String(), 'pais': country, 'moeda': currency}),
      );
}

/// Guarda cotações novas (só troca as guardadas se estas forem mais recentes).
Future<void> saveOfflineRates(Map<String, double> rates, DateTime? at) async {
  if (rates.isEmpty) return;
  final old = await OfflineCopy.load();
  if (old != null && old.ratesAt != null && at != null && !at.isAfter(old.ratesAt!) && old.rates.isNotEmpty) return;
  await OfflineCopy({...?old?.rates, ...rates}, at ?? DateTime.now(), old?.country, old?.currency)._save();
}

/// Depois de carregar os dados: guarda o destino da próxima viagem e as cotações (se forem mais novas).
Future<void> saveOfflineCopy(AppData d) async {
  final g = nextTrip(d);
  final old = await OfflineCopy.load();
  await OfflineCopy(old?.rates ?? const {}, old?.ratesAt, g == null ? null : tripCountry(g), g == null ? null : localCurrency(g))._save();
  await saveOfflineRates(d.rates, d.ratesAt);
}
