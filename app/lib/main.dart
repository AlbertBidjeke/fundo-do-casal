import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'conquistas.dart' show medals;
import 'config.dart';
import 'country_tips.dart';
import 'currency.dart';
import 'destination.dart';
import 'format.dart';
import 'native.dart';
import 'plan.dart';
import 'seen.dart';
import 'screens/aporte_sheet.dart';
import 'screens/converter.dart';
import 'screens/currencies.dart';
import 'screens/goals.dart';
import 'screens/import_page.dart';
import 'screens/login.dart';
import 'screens/pages.dart';
import 'screens/settings.dart';
import 'screens/summary_sheet.dart';
import 'screens/tips.dart';
import 'screens/trip_page.dart';
import 'milestones.dart';
import 'model.dart';
import 'state.dart';
import 'summary.dart' show summaryMonth;
import 'theme.dart';
import 'trip.dart';
import 'update.dart';
import 'year_review.dart' show reviewTileYear;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  final prefs = await SharedPreferences.getInstance();
  discreet.value = prefs.getBool('discreto_padrao') ?? false;
  destinationMode.value = DestinationMode.values.asNameMap()[prefs.getString(destinationPrefKey)] ?? DestinationMode.auto;
  await seen.load();
  runApp(const FundoApp());
}

class FundoApp extends StatelessWidget {
  const FundoApp({super.key});

  @override
  Widget build(BuildContext context) {
    // perto da viagem o app veste as cores da bandeira do destino
    return ValueListenableBuilder<Destination?>(
      valueListenable: destination,
      builder: (context, dest, _) => MaterialApp(
        title: 'Fundo do Casal',
        debugShowCheckedModeBanner: false,
        // Tudo em português, inclusive o calendário e os botões padrão (Cancelar, OK...)
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: buildTheme(Brightness.light, seed: dest?.colors.seed),
        darkTheme: buildTheme(Brightness.dark, seed: dest?.colors.seed),
        home: const Root(),
      ),
    );
  }
}

/// Decide entre login, bloqueio e o app.
class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> with WidgetsBindingObserver {
  final s = AppState();
  bool _ready = false, _hasSession = false, _locked = true;
  DateTime? _pausedAt;
  bool _authing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.addListener(_onState);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onState() {
    if (s.loggedOut && _hasSession) setState(() => _hasSession = false);
  }

  Future<void> _start() async {
    _hasSession = await s.api.loadSession();
    setState(() => _ready = true);
    if (_hasSession) await _unlock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    if (st == AppLifecycleState.paused || st == AppLifecycleState.hidden) {
      _pausedAt ??= DateTime.now();
    } else if (st == AppLifecycleState.resumed) {
      final away = _pausedAt == null ? Duration.zero : DateTime.now().difference(_pausedAt!);
      _pausedAt = null;
      if (_hasSession && !_locked && away.inMinutes >= lockAfterMinutes) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  /// Pede a senha do celular (PIN, padrão, digital ou rosto).
  Future<void> _unlock() async {
    if (_authing) return;
    if (kIsWeb) {
      setState(() => _locked = false);
      return;
    }
    _authing = true;
    try {
      final auth = LocalAuthentication();
      if (!await auth.isDeviceSupported()) {
        setState(() => _locked = false); // celular sem senha: não há o que pedir
        return;
      }
      final ok = await auth.authenticate(localizedReason: 'Desbloqueie para ver o Fundo do Casal', persistAcrossBackgrounding: true);
      if (ok) setState(() => _locked = false);
    } catch (_) {
      // cancelado ou erro: continua bloqueado, com o botão para tentar de novo
    } finally {
      _authing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!_hasSession) {
      return LoginScreen(s, () {
        s.loggedOut = false;
        setState(() {
          _hasSession = true;
          _locked = false; // acabou de entrar com o convite
        });
      });
    }
    if (_locked) return _LockScreen(onUnlock: _unlock);
    return Home(s);
  }
}

class _LockScreen extends StatelessWidget {
  final VoidCallback onUnlock;
  const _LockScreen({required this.onUnlock});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.lock_outline, size: 64, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text('Fundo do Casal', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 24),
            FilledButton.icon(onPressed: onUnlock, icon: const Icon(Icons.fingerprint), label: const Text('Desbloquear')),
          ]),
        ),
      );
}

class Home extends StatefulWidget {
  final AppState s;
  const Home(this.s, {super.key});
  @override
  State<Home> createState() => _HomeState();
}

/// Ids das medalhas que o casal já ganhou (para a bolinha da aba Desafios).
List<String> _wonMedals(AppData d) => [for (final m in medals(d)) if (m.won) m.id];

class _HomeState extends State<Home> with WidgetsBindingObserver {
  String _tab = 'carteiras'; // aba aberta, pelo id: a posição muda quando a outra pessoa entra
  bool _partnerView = false; // na aba Carteiras: a carteira da outra pessoa (false: a minha)
  bool _fabWide = true; // "Registrar" com texto; vira só "+" enquanto a pessoa rola a tela para baixo
  String? _shortcut; // atalho do ícone que chegou antes dos dados (aporte e moeda precisam deles)
  late final Future<OfflineCopy?> _offline = OfflineCopy.load(); // destino guardado, para as dicas sem internet
  AppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.addListener(_changed);
    discreet.addListener(_changed);
    destination.addListener(_changed);
    seen.addListener(_changed);
    _boot();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    s.removeListener(_changed);
    discreet.removeListener(_changed);
    destination.removeListener(_changed);
    seen.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    // espera um instante: se o app trancou por inatividade, esta tela sai e o aviso fica para depois do desbloqueio
    if (st == AppLifecycleState.resumed) {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        if (mounted) _checkReminder();
      });
    }
  }

  Future<void> _boot() async {
    final loading = s.refresh();
    await _converterShortcut(); // não espera os dados: abre na hora, mesmo sem internet
    await loading;
    await s.checkSinceLast();
    await _checkReminder();
    await _checkMilestones();
    _checkUpdate();
  }

  /// Atalho "Conversor" do ícone: abre na hora, sem esperar os dados nem a internet.
  /// Os outros atalhos ficam guardados para quando os dados chegarem.
  Future<void> _converterShortcut() async {
    _shortcut ??= await Native.openedFromShortcut();
    if (_shortcut == 'conversor' && mounted) {
      _shortcut = null;
      unawaited(showConverter(context, s));
    }
  }

  Future<void> _checkReminder() async {
    await _converterShortcut();
    if (s.data == null) return;
    if (await Native.openedFromReminder() && mounted) {
      await showAporteSheet(context, s, fromReminder: true);
    }
    if (await Native.openedFromSummary() && mounted) {
      await showMonthSummary(context, s);
    }
    final shortcut = _shortcut;
    _shortcut = null;
    if (!mounted) return;
    if (shortcut == 'aporte') await showAporteSheet(context, s);
    if (shortcut == 'moeda') await _buyCurrency();
    // extrato compartilhado pelo app do banco (ou aberto pelos arquivos do celular)
    try {
      final shared = await Native.openedWithFile();
      if (shared != null && mounted) openSharedImport(context, s, shared.$1, shared.$2);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não consegui abrir o arquivo compartilhado. Tente por Ajustes > Importar extratos.')),
        );
      }
    }
  }

  /// Linha acima do título: o nome do app, ou a contagem para a viagem quando o app está com as cores do destino.
  String _caption() {
    final dest = destination.value;
    if (dest == null) return 'Fundo do Casal';
    final n = dest.daysLeft;
    final when = n > 1 ? 'Faltam $n dias' : n == 1 ? 'É amanhã!' : n == 0 ? 'É hoje! Boa viagem' : 'Boa viagem!';
    return '${flagOf(dest.country)}  $when · ${countryOf(dest.country)?.shortCountry ?? ''}';
  }

  /// Atalho "Registrar compra de moeda": abre a compra na viagem (pergunta qual, se houver mais de uma).
  Future<void> _buyCurrency() async {
    final d = s.data!;
    final trips = d.goals.where((g) => isAbroad(g) && TripStatus(s, g).daysLeft >= 0).toList();
    if (trips.isEmpty) {
      setState(() => _tab = 'metas');
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Crie uma meta de viagem para o exterior para registrar compras de moeda.')));
      return;
    }
    var g = trips.first;
    if (trips.length > 1) {
      final picked = await showModalBottomSheet<Goal>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Compra de moeda para qual viagem?', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final t in trips)
              ListTile(
                leading: Text(t.country == null ? '✈️' : flagOf(t.country!), style: const TextStyle(fontSize: 24)),
                title: Text(t.name),
                onTap: () => Navigator.pop(context, t),
              ),
            const SizedBox(height: 8),
          ]),
        ),
      );
      if (picked == null || !mounted) return;
      g = picked;
    }
    final country = g.country == null ? null : countryOf(g.country!);
    final code = g.currencyPlan?.currency ?? (g.currency != 'BRL' ? g.currency : country == null ? 'USD' : planCurrencyOf(country.code));
    await showPurchaseEditor(context, s, g, null, item: 'moeda', currency: code);
  }

  /// Comemora os marcos alcançados desde a última vez que o app abriu.
  Future<void> _checkMilestones() async {
    if (s.data == null) return;
    final news = await newMilestones(s);
    if (news.isNotEmpty && mounted) await showCelebration(context, news);
  }

  Future<void> _checkUpdate() async {
    try {
      final u = await Updater.check();
      if (u != null && mounted) await showUpdateDialog(context, u);
    } catch (_) {/* sem internet: tenta na próxima abertura */}
  }

  @override
  Widget build(BuildContext context) {
    final d = s.data;
    if (d == null) {
      return Scaffold(
        body: Center(
          child: s.loading || s.error == null
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(s.error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: s.refresh, child: const Text('Tentar de novo')),
                    const SizedBox(height: 24),
                    // sem internet (na viagem, por exemplo): o que funciona com a cópia guardada no celular
                    OutlinedButton.icon(
                      onPressed: () => showConverter(context, s),
                      icon: const Icon(Icons.currency_exchange),
                      label: const Text('Conversor de moedas'),
                    ),
                    FutureBuilder<OfflineCopy?>(
                      future: _offline,
                      builder: (context, snap) => switch (snap.data?.country) {
                        final c? when countryTips.containsKey(c) => Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: OutlinedButton.icon(
                              onPressed: () => openTips(context, c),
                              icon: Text(flagOf(c)),
                              label: Text(tipsTitle(c)),
                            ),
                          ),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                  ]),
                ),
        ),
      );
    }
    final partner = d.partner;
    final shown = partner != null && _partnerView ? partner : d.me;
    final pages = <({String id, String label, IconData icon, IconData selected, String title, Widget page})>[
      // as duas carteiras numa aba só, com a escolha em cima (com uma aba para cada pessoa, seis abas não cabiam)
      (
        id: 'carteiras',
        label: partner == null ? 'Eu' : 'Carteiras',
        icon: partner == null ? Icons.person_outline : Icons.account_balance_wallet_outlined,
        selected: partner == null ? Icons.person : Icons.account_balance_wallet,
        title: shown.id == d.me.id ? 'Olá, ${cap(d.me.name)}' : 'Carteira de ${cap(shown.name)}',
        page: WalletsPage(s, shown, (v) => setState(() => _partnerView = v)),
      ),
      (id: 'casal', label: 'Casal', icon: Icons.people_outline, selected: Icons.people, title: 'Juntos', page: CouplePage(s)),
      // desafios e conquistas (sequência, desafio do mês, cartela, calendário, marcos); o dinheiro e os relatórios dele
      // (resumo do mês, retrospectiva, inflação) ficam no Casal. Nome curto: cada aba tem uns 72 pontos de largura
      // num celular de 360, e nome comprido quebra em duas linhas
      (
        id: 'desafios',
        label: 'Desafios',
        icon: Icons.emoji_events_outlined,
        selected: Icons.emoji_events,
        title: 'Desafios e conquistas',
        page: ChallengesPage(s),
      ),
      (id: 'metas', label: 'Metas', icon: Icons.flag_outlined, selected: Icons.flag, title: 'Metas', page: GoalsPage(s)),
      (
        id: 'moedas',
        label: 'Moedas',
        icon: Icons.currency_exchange_outlined,
        selected: Icons.currency_exchange,
        title: 'Moedas da viagem',
        page: CurrenciesPage(s),
      ),
    ];
    // bolinhas, sem valores: resumo do mês ou retrospectiva que ainda não foram abertos neste celular, e desafio de
    // um mês que já passou esperando a resposta ("Como foi?")
    final summary = summaryMonth(d), review = reviewTileYear(d);
    final month = d.today.substring(0, 7);
    // na primeira vez, guarda as medalhas que já tinham, para a bolinha só aparecer com uma nova
    if (seen.medalsUnset) WidgetsBinding.instance.addPostFrameCallback((_) => seen.sawMedals(_wonMedals(d)));
    final dots = {
      'casal': (summary != null && seen.newSummary(summary)) || (review != null && seen.newReview(review)),
      'desafios': d.challenges.any((c) => c.active && c.month.compareTo(month) < 0) || seen.newMedals(_wonMedals(d)),
    };
    final found = pages.indexWhere((p) => p.id == _tab);
    final tab = found < 0 ? 0 : found;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_caption(), style: Theme.of(context).textTheme.labelMedium?.copyWith(color: muted, letterSpacing: 0.4)),
          Text(pages[tab].title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 22)),
        ]),
        actions: [
          IconButton(
            tooltip: discreet.value ? 'Mostrar valores' : 'Esconder valores',
            icon: Icon(discreet.value ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            onPressed: () => discreet.value = !discreet.value,
          ),
          IconButton(
            tooltip: 'Ajustes',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SettingsPage(s))),
          ),
        ],
        bottom: s.loading
            ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2))
            : switch (destination.value) {
                // clima de viagem: as faixas da bandeira do destino embaixo do título
                final dest? => PreferredSize(
                    preferredSize: const Size.fromHeight(4),
                    child: Row(children: [for (final c in dest.colors.stripes) Expanded(child: Container(height: 4, color: c))]),
                  ),
                null => null,
              },
      ),
      body: Column(children: [
        if (s.error != null)
          MaterialBanner(content: Text(s.error!), actions: [TextButton(onPressed: s.refresh, child: const Text('Tentar de novo'))]),
        if (partner == null)
          const MaterialBanner(
            content: Text('Quando a outra pessoa entrar com o convite dela, a tela dela aparece aqui.'),
            actions: [SizedBox.shrink()],
          ),
        Expanded(
          child: NotificationListener<UserScrollNotification>(
            onNotification: (n) {
              final wide = switch (n.direction) {
                ScrollDirection.reverse => false,
                ScrollDirection.forward => true,
                ScrollDirection.idle => n.metrics.pixels <= 0 ? true : _fabWide,
              };
              if (n.metrics.axis == Axis.vertical && wide != _fabWide) setState(() => _fabWide = wide);
              return false;
            },
            child: pages[tab].page,
          ),
        ),
      ]),
      floatingActionButton: pages[tab].id == 'moedas'
          ? FloatingActionButton.extended(
              tooltip: 'Converter um valor para reais',
              isExtended: _fabWide,
              onPressed: () => showConverter(context, s),
              icon: const Icon(Icons.currency_exchange),
              label: const Text('Conversor'),
            )
          : FloatingActionButton.extended(
              tooltip: 'Registrar aporte ou saque',
              isExtended: _fabWide,
              onPressed: () => showAporteSheet(context, s),
              icon: const Icon(Icons.add),
              label: const Text('Registrar'),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() {
          _tab = pages[i].id;
          _fabWide = true;
        }),
        destinations: [
          for (final p in pages)
            NavigationDestination(
              icon: Badge(isLabelVisible: dots[p.id] ?? false, child: Icon(p.icon)),
              selectedIcon: Badge(isLabelVisible: dots[p.id] ?? false, child: Icon(p.selected)),
              label: p.label,
              tooltip: dots[p.id] ?? false ? '${p.label} · novidade' : null,
            ),
        ],
      ),
    );
  }
}
