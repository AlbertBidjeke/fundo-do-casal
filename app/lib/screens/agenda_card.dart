// Agenda (Google Agenda e outras): um link secreto que a agenda assina, com a viagem, os prazos, os cancelamentos
// grátis, as tarefas da viagem, os vencimentos, os dias de aporte e o aniversário do fundo. Nenhum valor vai para lá.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api.dart';
import '../state.dart';
import '../widgets.dart';

/// Onde o celular guarda o link da agenda: o servidor guarda só o resumo do segredo, então o link inteiro
/// só existe no celular que o criou.
String agendaPrefKey(int personId) => 'agenda_url_$personId';

/// "11/12 às 14:32" (no horário do celular) da data do servidor ("2026-12-11 17:32:05", em UTC).
String agendaFetchedText(String utc, {DateTime? now}) {
  final t = DateTime.parse('${utc.replaceFirst(' ', 'T')}Z').toLocal();
  final n = now ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final day = t.year == n.year && t.month == n.month && t.day == n.day ? 'hoje' : 'em ${two(t.day)}/${two(t.month)}';
  return '$day às ${two(t.hour)}:${two(t.minute)}';
}

class AgendaCard extends StatefulWidget {
  final AppState s;
  const AgendaCard(this.s, {super.key});
  @override
  State<AgendaCard> createState() => _AgendaCardState();
}

class _AgendaCardState extends State<AgendaCard> {
  bool _loading = true;
  bool _busy = false;
  bool _on = false;
  String? _url; // o link inteiro, guardado só neste celular
  String? _fetched; // última busca da agenda (UTC, do servidor)
  String? _error;

  String get _key => agendaPrefKey(widget.s.data!.me.id);

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final st = await widget.s.api.agendaStatus();
      final on = st['ativa'] == true;
      if (!on) await prefs.remove(_key); // desligada em outro celular: o link guardado aqui não vale mais
      if (!mounted) return;
      setState(() {
        _on = on;
        _url = on ? prefs.getString(_key) : null;
        _fetched = st['buscada_em'] as String?;
        _error = null;
        _loading = false;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _url = prefs.getString(_key);
        _on = _url != null;
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<bool> _confirm(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
          ],
        ),
      ) ==
      true;

  /// Cria o link ou troca por um novo: o antigo para de funcionar na hora.
  Future<void> _create({bool replace = false}) async {
    if (replace &&
        !await _confirm(
          'Trocar o link da agenda?',
          'O link atual para de funcionar na hora. Depois, troque também na agenda: remova a agenda "Fundo do Casal" '
              'e adicione o link novo.',
          'Trocar',
        )) {
      return;
    }
    setState(() => _busy = true);
    try {
      final url = await widget.s.api.createAgenda();
      await (await SharedPreferences.getInstance()).setString(_key, url);
      if (!mounted) return;
      setState(() {
        _on = true;
        _url = url;
        _fetched = null;
        _error = null;
        _busy = false;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(e.message);
    }
  }

  Future<void> _off() async {
    if (!await _confirm(
      'Desligar a agenda?',
      'O link para de funcionar e as datas param de atualizar. Para tirar as que já estão lá, remova a agenda '
          '"Fundo do Casal" no Google Agenda.',
      'Desligar',
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.s.api.deleteAgenda();
      await (await SharedPreferences.getInstance()).remove(_key);
      if (!mounted) return;
      setState(() {
        _on = false;
        _url = null;
        _fetched = null;
        _busy = false;
      });
      _snack('Agenda desligada.');
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(e.message);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _url!));
    if (mounted) _snack('Link copiado.');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final muted = t.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    return SectionCard(
      title: 'Agenda do Google',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'A viagem, os prazos das metas, os cancelamentos grátis, as tarefas da viagem, os vencimentos dos seus '
          'investimentos, os dias de aporte e o aniversário do fundo, na sua agenda. Nenhum valor vai para lá.',
          style: muted,
        ),
        const SizedBox(height: 12),
        if (_loading)
          const LinearProgressIndicator()
        else if (!_on)
          FilledButton.tonalIcon(
            onPressed: _busy ? null : _create,
            icon: const Icon(Icons.event_outlined),
            label: Text(_busy ? 'Criando…' : 'Criar o link da agenda'),
          )
        else ...[
          if (_url != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
              // o link inteiro, quebrado em linhas (sem rolagem própria, que prenderia a rolagem da página)
              child: SelectableText(_url!, style: t.bodySmall?.copyWith(fontFamily: 'monospace')),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(onPressed: _copy, icon: const Icon(Icons.copy), label: const Text('Copiar o link')),
            const SizedBox(height: 16),
            Text('Para pôr no Google Agenda', style: t.titleSmall),
            const SizedBox(height: 6),
            for (final (i, step) in const [
              'Copie o link.',
              'No computador, abra calendar.google.com.',
              'Ao lado de Outras agendas, clique no + e escolha Do URL.',
              'Cole o link e clique em Adicionar agenda.',
            ].indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('${i + 1}. $step', style: t.bodyMedium),
              ),
            const SizedBox(height: 4),
            Text(
              'Depois ela aparece no celular também. O Google busca as datas sozinho, algumas vezes por dia: '
              'uma mudança no app pode levar algumas horas para chegar lá.',
              style: muted,
            ),
            const SizedBox(height: 12),
            InfoBox(
              Icons.lock_outline,
              'Quem tiver o link vê as datas e os nomes das metas. Não mande para ninguém; se ele vazar, troque o link.',
              color: cs.tertiary,
            ),
          ] else
            InfoBox(
              Icons.info_outline,
              'O link está ligado, mas foi criado em outro celular (ou antes de reinstalar o app). '
              'Para ver o link aqui, troque por um novo.',
            ),
          const SizedBox(height: 12),
          Text(
            _fetched == null
                ? 'A agenda ainda não buscou as datas. Depois de colar o link, pode levar algumas horas.'
                : 'A agenda buscou as datas ${agendaFetchedText(_fetched!)}.',
            style: muted,
          ),
          const SizedBox(height: 4),
          Wrap(spacing: 8, children: [
            TextButton.icon(
              onPressed: _busy ? null : () => _create(replace: true),
              icon: const Icon(Icons.autorenew),
              label: const Text('Trocar o link'),
            ),
            TextButton.icon(onPressed: _busy ? null : _off, icon: const Icon(Icons.link_off), label: const Text('Desligar')),
          ]),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: muted?.copyWith(color: cs.error)),
        ],
      ]),
    );
  }
}
