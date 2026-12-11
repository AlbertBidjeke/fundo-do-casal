// Foto de capa das metas: baixada do servidor uma vez por versão e guardada no celular.

import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'state.dart';
import 'theme.dart';

final _memory = <int, (String, Uint8List)>{}; // meta -> (versão, bytes)
final _loading = <String, Future<Uint8List?>>{};

String _key(int goalId) => 'foto_meta_$goalId';

/// Bytes da foto da meta (null se não tiver). Baixa só quando a versão muda; sem internet, usa a guardada.
Future<Uint8List?> goalPhotoBytes(AppState s, int goalId) async {
  final version = s.data?.photos[goalId];
  if (version == null) return null;
  final m = _memory[goalId];
  if (m != null && m.$1 == version) return m.$2;
  final k = '$goalId|$version';
  // o bloco com chaves não devolve nada: com "=> _loading.remove(k)" o whenComplete esperaria o próprio Future e travava
  return _loading[k] ??= _fetch(s, goalId, version).whenComplete(() {
    _loading.remove(k);
  });
}

Future<Uint8List?> _fetch(AppState s, int goalId, String version) async {
  final prefs = await SharedPreferences.getInstance();
  final saved = prefs.getString(_key(goalId));
  final bar = saved?.indexOf('|') ?? -1;
  if (saved != null && bar > 0 && saved.substring(0, bar) == version) {
    final bytes = base64Decode(saved.substring(bar + 1));
    _memory[goalId] = (version, bytes);
    return bytes;
  }
  try {
    final bytes = await s.api.goalPhoto(goalId);
    if (bytes == null) return null;
    _memory[goalId] = (version, bytes);
    await prefs.setString(_key(goalId), '$version|${base64Encode(bytes)}');
    return bytes;
  } catch (_) {
    return saved != null && bar > 0 ? base64Decode(saved.substring(bar + 1)) : null; // sem internet: a anterior
  }
}

/// Guarda a foto que acabou de ser enviada (ou esquece a que foi tirada), sem baixar de novo.
Future<void> _remember(int goalId, String? version, Uint8List? bytes) async {
  final prefs = await SharedPreferences.getInstance();
  if (version == null || bytes == null) {
    _memory.remove(goalId);
    await prefs.remove(_key(goalId));
  } else {
    _memory[goalId] = (version, bytes);
    await prefs.setString(_key(goalId), '$version|${base64Encode(bytes)}');
  }
}

/// Monta o widget com a foto da meta ([photo] é null enquanto carrega ou se a meta não tiver foto).
class GoalPhotoBuilder extends StatefulWidget {
  final AppState s;
  final int goalId;
  final Widget Function(BuildContext context, ImageProvider? photo) builder;
  const GoalPhotoBuilder(this.s, this.goalId, {required this.builder, super.key});
  @override
  State<GoalPhotoBuilder> createState() => _GoalPhotoBuilderState();
}

class _GoalPhotoBuilderState extends State<GoalPhotoBuilder> {
  String? _version;
  MemoryImage? _image; // a mesma instância entre um build e outro: a imagem não pisca

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(GoalPhotoBuilder old) {
    super.didUpdateWidget(old);
    if (widget.s.data?.photos[widget.goalId] != _version || old.goalId != widget.goalId) _load();
  }

  Future<void> _load() async {
    final version = widget.s.data?.photos[widget.goalId];
    _version = version;
    if (version == null) {
      if (_image != null) setState(() => _image = null);
      return;
    }
    final bytes = await goalPhotoBytes(widget.s, widget.goalId);
    if (!mounted || _version != version) return;
    setState(() => _image = bytes == null ? null : MemoryImage(bytes));
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _image);
}

/// Escolher, trocar ou tirar a foto de capa (no editor da meta). A foto vai reduzida para o servidor.
class GoalPhotoPicker extends StatefulWidget {
  final AppState s;
  final int goalId;
  const GoalPhotoPicker(this.s, this.goalId, {super.key});
  @override
  State<GoalPhotoPicker> createState() => _GoalPhotoPickerState();
}

class _GoalPhotoPickerState extends State<GoalPhotoPicker> {
  bool _busy = false;
  String? _error;

  Future<void> _pick() async {
    setState(() => _error = null);
    final XFile? x;
    try {
      // reduzida no próprio celular: ~1.440 px e JPEG 80% dá uns 200–400 KB
      x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1440, maxHeight: 1440, imageQuality: 80);
    } catch (_) {
      setState(() => _error = 'Não consegui abrir as fotos do celular.');
      return;
    }
    if (x == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await x.readAsBytes();
      final png = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final version = await widget.s.api.saveGoalPhoto(widget.goalId, bytes, png ? 'image/png' : 'image/jpeg');
      await _remember(widget.goalId, version, bytes);
      await widget.s.refresh();
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Não consegui usar esta foto.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await widget.s.run((api) => api.deleteGoalPhoto(widget.goalId));
    if (err == null) await _remember(widget.goalId, null, null);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final has = widget.s.data?.photos.containsKey(widget.goalId) ?? false;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Foto de capa', style: t.titleSmall),
      const SizedBox(height: 8),
      Row(children: [
        GoalPhotoBuilder(
          widget.s,
          widget.goalId,
          builder: (context, photo) => Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: Palette.soft(context),
              borderRadius: BorderRadius.circular(14),
              image: photo == null ? null : DecorationImage(image: photo, fit: BoxFit.cover),
            ),
            child: photo == null ? Icon(Icons.landscape_outlined, color: Palette.muted(context)) : null,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Wrap(spacing: 8, runSpacing: 4, children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : _pick,
              icon: const Icon(Icons.photo_library_outlined, size: 18),
              label: Text(has ? 'Trocar foto' : 'Escolher foto'),
            ),
            if (has) TextButton(onPressed: _busy ? null : _remove, child: const Text('Tirar')),
          ]),
        ),
      ]),
      const SizedBox(height: 4),
      Text('Uma foto do destino aparece no fundo do cartão da meta. Só vocês dois veem.', style: t.bodySmall?.copyWith(color: Palette.muted(context))),
      if (_busy) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
      if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ]);
  }
}
