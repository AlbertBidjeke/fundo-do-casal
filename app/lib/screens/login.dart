import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../config.dart';
import '../state.dart';

/// Entrada: o código de convite é digitado uma vez em cada celular.
class LoginScreen extends StatefulWidget {
  final AppState s;
  final VoidCallback onDone;
  const LoginScreen(this.s, this.onDone, {super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  bool get _complete => _code.text.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').length == 8;

  Future<void> _enter(Future<void> Function() login) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await login();
      widget.onDone();
    } on ApiError catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Icon(Icons.savings_outlined, size: 72, color: cs.primary),
                  const SizedBox(height: 16),
                  Text('Fundo do Casal', textAlign: TextAlign.center, style: t.headlineMedium),
                  const SizedBox(height: 8),
                  Text('Acompanhem juntos o que cada um guarda.', textAlign: TextAlign.center, style: t.bodyLarge),
                  const SizedBox(height: 40),
                  TextField(
                    controller: _code,
                    enabled: !_busy,
                    textAlign: TextAlign.center,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: t.headlineSmall?.copyWith(letterSpacing: 4),
                    inputFormatters: [_CodeFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'Código de convite',
                      hintText: 'ABCD-2345',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() => _error = null),
                    onSubmitted: (_) => _complete ? _enter(() => widget.s.api.loginCode(_code.text)) : null,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy || !_complete ? null : () => _enter(() => widget.s.api.loginCode(_code.text)),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    child: const Text('Entrar'),
                  ),
                  if (_busy) const Padding(padding: EdgeInsets.only(top: 16), child: LinearProgressIndicator()),
                  if (_error != null)
                    Padding(padding: const EdgeInsets.only(top: 16), child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: cs.error))),
                  const SizedBox(height: 24),
                  Text('Só precisa fazer isso uma vez neste celular. O código vale uma única vez, por 48 horas. '
                      'Depois, o app abre com a senha ou a digital do celular.',
                      textAlign: TextAlign.center, style: t.bodySmall),
                  if (devLogin) ...[
                    const SizedBox(height: 32),
                    Text('Modo de teste (só no computador)', textAlign: TextAlign.center, style: t.labelMedium),
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: _busy ? null : () => _enter(() => widget.s.api.loginDev('ele@teste.local')), child: const Text('Entrar como Ele (teste)')),
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: _busy ? null : () => _enter(() => widget.s.api.loginDev('ela@teste.local')), child: const Text('Entrar como Ela (teste)')),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Deixa o código no formato ABCD-2345 enquanto a pessoa digita.
class _CodeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var raw = newValue.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (raw.length > 8) raw = raw.substring(0, 8);
    final text = raw.length > 4 ? '${raw.substring(0, 4)}-${raw.substring(4)}' : raw;
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
