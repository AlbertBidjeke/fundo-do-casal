import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../format.dart';
import '../native.dart';
import '../state.dart';
import '../update.dart';
import '../widgets.dart';

class SettingsPage extends StatefulWidget {
  final AppState s;
  const SettingsPage(this.s, {super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final me = widget.s.data!.me;
  late final _name = TextEditingController(text: me.name);
  late int _day = me.reminderDay;
  late bool _on = me.reminderOn;
  late final _quick = [for (var i = 0; i < 3; i++) TextEditingController(text: i < me.quickCents.length ? (me.quickCents[i] / 100).toStringAsFixed(0) : '')];
  bool _discreetDefault = false;
  bool _busy = false;
  String _checking = '';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => setState(() => _discreetDefault = p.getBool('discreto_padrao') ?? false));
    Updater.loadInfo().then((_) => setState(() {}));
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _save() async {
    final q = _quick.map((c) => parseCents(c.text)).whereType<int>().where((c) => c >= 100).toList();
    if (_name.text.trim().isEmpty || q.isEmpty) {
      _snack('Preencha o nome e pelo menos um valor rápido.');
      return;
    }
    setState(() => _busy = true);
    final err = await widget.s.run((api) => api.updateMe(name: _name.text.trim(), reminderDay: _day, reminderOn: _on, quickCents: q));
    if (!mounted) return;
    setState(() => _busy = false);
    _snack(err ?? (_on ? 'Salvo. Lembrete todo dia $_day, às 9h.' : 'Salvo. Lembrete desligado.'));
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
          child: TextField(controller: _name, maxLength: 40, decoration: const InputDecoration(labelText: 'Nome que aparece no app', border: OutlineInputBorder())),
        ),
        SectionCard(
          title: 'Lembrete mensal',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Avisar no dia do aporte'), value: _on, onChanged: (v) => setState(() => _on = v)),
            DropdownButtonFormField<int>(
              initialValue: _day,
              decoration: const InputDecoration(labelText: 'Dia do mês (às 9h)', border: OutlineInputBorder()),
              items: [for (var d = 1; d <= 28; d++) DropdownMenuItem(value: d, child: Text('Dia $d'))],
              onChanged: _on ? (v) => setState(() => _day = v!) : null,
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
                    decoration: InputDecoration(prefixText: 'R\$ ', border: const OutlineInputBorder(), labelText: i == 0 ? 'Principal' : 'Opção ${i + 1}'),
                  ),
                ),
                if (i < 2) const SizedBox(width: 8),
              ],
            ]),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Salvando…' : 'Salvar')),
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
