import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../business_days.dart';
import '../calc.dart';
import '../destination.dart';
import '../format.dart';
import '../help.dart';
import '../native.dart';
import '../state.dart';
import '../update.dart';
import '../widgets.dart';
import '../year_review.dart';
import 'agenda_card.dart';
import 'couple_profile.dart';
import 'import_page.dart';
import 'year_review.dart';

class SettingsPage extends StatefulWidget {
  final AppState s;
  const SettingsPage(this.s, {super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final me = widget.s.data!.me;
  late final _name = TextEditingController(text: me.realName);
  late int _day = me.reminderDay;
  late bool _on = me.reminderOn;
  // aporte programado no banco: o app registra sozinho no dia
  late final _prog0 = widget.s.data!.programadoOf(me.id);
  late bool _prog = _prog0 != null;
  late final _progValue = TextEditingController(text: _centsText(_prog0?.cents ?? (me.quickCents.isEmpty ? 0 : me.quickCents.first)));
  late int _progDay = _prog0?.day ?? (me.reminderDay <= 28 ? me.reminderDay : 5);

  static String _centsText(int c) => c <= 0 ? '' : c % 100 == 0 ? '${c ~/ 100}' : (c / 100).toStringAsFixed(2).replaceAll('.', ',');

  /// "Próximo: seg. 07/12/2026, às 9h."
  String _nextText() {
    final today = widget.s.data!.today;
    final next = reminderDates(today, _day, months: 3).firstWhere((x) => x.compareTo(today) > 0, orElse: () => today);
    const wd = ['seg.', 'ter.', 'qua.', 'qui.', 'sex.', 'sáb.', 'dom.'];
    return 'Próximo: ${wd[parseIso(next).weekday - 1]} ${dateBr(next)}, às 9h.'
        '${isBusinessCode(_day) ? ' Pula fim de semana e feriado nacional.' : ''}';
  }
  late final _quick = [for (var i = 0; i < 3; i++) TextEditingController(text: i < me.quickCents.length ? (me.quickCents[i] / 100).toStringAsFixed(0) : '')];
  bool _discreetDefault = false;
  bool _summary = true;
  bool _busy = false;
  String _checking = '';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => setState(() {
          _discreetDefault = p.getBool('discreto_padrao') ?? false;
          _summary = p.getBool(summaryPrefKey) ?? true;
        }));
    Updater.loadInfo().then((_) => setState(() {}));
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _save() async {
    final q = _quick.map((c) => parseCents(c.text)).whereType<int>().where((c) => c >= 100).toList();
    if (_name.text.trim().isEmpty || q.isEmpty) {
      _snack('Preencha o nome e pelo menos um valor rápido.');
      return;
    }
    final progCents = parseCents(_progValue.text);
    if (_prog && (progCents == null || progCents < 100)) {
      _snack('Informe o valor da compra programada (a partir de R\$ 1).');
      return;
    }
    final hadProg = widget.s.data?.programadoOf(me.id) != null;
    setState(() => _busy = true);
    final err = await widget.s.run((api) async {
      await api.updateMe(name: _name.text.trim(), reminderDay: _day, reminderOn: _on, quickCents: q);
      if (_prog) {
        await api.saveProgramado(progCents!, _progDay);
      } else if (hadProg) {
        await api.deleteProgramado();
      }
    });
    if (!mounted) return;
    setState(() => _busy = false);
    final when = isBusinessCode(_day) ? 'no ${reminderLabel(_day).toLowerCase()}' : 'todo dia $_day';
    _snack(err ??
        [
          _on ? 'Salvo. Lembrete $when, às 9h.' : 'Salvo. Lembrete desligado.',
          if (_prog) 'Todo dia $_progDay, o app registra a compra programada para você confirmar.',
        ].join(' '));
  }

  Future<void> _checkUpdate() async {
    setState(() => _checking = 'Procurando…');
    try {
      final u = await Updater.check();
      if (!mounted) return;
      setState(() => _checking = u == null ? 'Você já tem a versão mais nova.' : '');
      if (u != null) await showUpdateDialog(context, u);
    } catch (_) {
      setState(() => _checking = 'Não consegui verificar agora.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        SectionCard(
          title: 'Você',
          child: TextField(controller: _name, maxLength: 40, decoration: const InputDecoration(labelText: 'Nome que aparece no app')),
        ),
        CoupleProfileCard(widget.s),
        SectionCard(
          title: 'Lembrete mensal',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Avisar no dia do aporte'), value: _on, onChanged: (v) => setState(() => _on = v)),
            DropdownButtonFormField<int>(
              initialValue: _day,
              decoration: const InputDecoration(labelText: 'Quando (às 9h)'),
              items: [
                // dia do salário: dia útil, sem fim de semana e feriado
                for (final c in const [101, 102, 103, 104, 105, lastBusinessDay]) DropdownMenuItem(value: c, child: Text(reminderLabel(c))),
                for (var d = 1; d <= 28; d++) DropdownMenuItem(value: d, child: Text('Dia $d')),
              ],
              onChanged: _on ? (v) => setState(() => _day = v!) : null,
            ),
            if (_on)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  Expanded(child: Text(_nextText(), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))),
                  if (isBusinessCode(_day)) const HelpButton(Topic.diaUtil),
                ]),
              ),
            const SizedBox(height: 16),
            const Text('Valores rápidos do lembrete'),
            const SizedBox(height: 8),
            Row(children: [
              for (var i = 0; i < 3; i++) ...[
                Expanded(
                  child: TextField(
                    controller: _quick[i],
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(prefixText: 'R\$ ', labelText: i == 0 ? 'Principal' : 'Opção ${i + 1}'),
                  ),
                ),
                if (i < 2) const SizedBox(width: 8),
              ],
            ]),
          ]),
        ),
        SectionCard(
          title: 'Aporte programado no banco',
          trailing: const HelpButton(Topic.programado),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('A compra já é programada no banco'),
              subtitle: const Text('No dia, o app registra o aporte sozinho e pede para você confirmar.'),
              value: _prog,
              onChanged: (v) => setState(() => _prog = v),
            ),
            if (_prog)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: TextField(
                    controller: _progValue,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(prefixText: 'R\$ ', labelText: 'Valor'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _progDay,
                    decoration: const InputDecoration(labelText: 'Dia da compra'),
                    items: [for (var d = 1; d <= 28; d++) DropdownMenuItem(value: d, child: Text('Dia $d'))],
                    onChanged: (v) => setState(() => _progDay = v!),
                  ),
                ),
              ]),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Salvando…' : 'Salvar')),
        ),
        SectionCard(
          title: 'Resumo do mês',
          child: Column(children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Avisar no dia 1, às 9h30'),
              subtitle: const Text('Quanto rendeu, quem aportou e as metas. A notificação não mostra valores.'),
              value: _summary,
              onChanged: (v) async {
                (await SharedPreferences.getInstance()).setBool(summaryPrefKey, v);
                setState(() => _summary = v);
                await Native.setSummary(on: v);
              },
            ),
            // cada ano aparece a partir de 15 de dezembro
            if (widget.s.data != null && reviewYears(widget.s.data!).isNotEmpty)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.auto_awesome_outlined),
                title: const Text('Retrospectiva do ano'),
                subtitle: const Text('Quanto guardaram, quanto rendeu, metas e marcos, ano a ano'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openYearReview(context, widget.s),
              ),
          ]),
        ),
        AgendaCard(widget.s),
        SectionCard(
          title: 'Importar extratos',
          child: Column(children: [
            for (final (kind, icon, title, sub) in [
              (ImportKind.bank, Icons.account_balance_outlined, 'Banco', 'OFX, CSV ou Excel: aplicações e resgates do Tesouro'),
              (ImportKind.b3, Icons.show_chart, 'B3', 'Área do Investidor > Movimentação, em Excel'),
              (ImportKind.wise, Icons.currency_exchange, 'Wise', 'CSV: câmbios para a moeda da viagem'),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(icon),
                title: Text(title),
                subtitle: Text(sub),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openImport(context, widget.s, kind),
              ),
            if (Native.available)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: InfoBox(
                  Icons.ios_share,
                  'Mais rápido: no app do banco, da Wise ou nos arquivos do celular, toque em Compartilhar e escolha Fundo do Casal.',
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
          ]),
        ),
        SectionCard(
          title: 'Privacidade',
          child: Column(children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Abrir sempre no modo discreto'),
              subtitle: const Text('Os valores aparecem como R\$ •••• até você tocar no olho.'),
              value: _discreetDefault,
              onChanged: (v) async {
                (await SharedPreferences.getInstance()).setBool('discreto_padrao', v);
                setState(() => _discreetDefault = v);
              },
            ),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.lock_outline),
              title: Text('Senha do celular'),
              subtitle: Text('Pedida ao abrir o app e depois de 5 minutos sem uso.'),
            ),
          ]),
        ),
        SectionCard(
          title: 'Clima de viagem',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              'Perto de uma viagem para fora, o app veste as cores da bandeira do destino e mostra a contagem no topo.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            SegmentedButton<DestinationMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: DestinationMode.auto, label: Text('Perto')),
                ButtonSegment(value: DestinationMode.always, label: Text('Sempre')),
                ButtonSegment(value: DestinationMode.never, label: Text('Nunca')),
              ],
              selected: {destinationMode.value},
              onSelectionChanged: (v) async {
                destinationMode.value = v.first;
                updateDestination(widget.s.data);
                setState(() {});
                (await SharedPreferences.getInstance()).setString(destinationPrefKey, v.first.name);
              },
            ),
            const SizedBox(height: 8),
            Text(
              'Perto: de 30 dias antes da ida até a volta. Sempre: desde já, enquanto houver viagem marcada.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ]),
        ),
        SectionCard(
          title: 'Aplicativo',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Versão ${Updater.version.isEmpty ? '…' : Updater.version}'),
            if (Native.available) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(onPressed: _checkUpdate, icon: const Icon(Icons.system_update), label: const Text('Procurar atualização')),
              if (_checking.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_checking)),
            ],
            const SizedBox(height: 16),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              onPressed: () async {
                await widget.s.logout();
                if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
              },
              icon: const Icon(Icons.logout),
              label: const Text('Sair deste aparelho'),
            ),
          ]),
        ),
      ]),
    );
  }
}
