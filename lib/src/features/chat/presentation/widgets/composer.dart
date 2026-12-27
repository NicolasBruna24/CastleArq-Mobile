import 'dart:convert';

import 'package:material_ui/material_ui.dart';

/// Campo de composición. Posee y libera su [TextEditingController].
/// El chat remoto exige sesión lista y valida el tamaño en bytes UTF-8.
class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.isSending,
    required this.isDemonstrationMode,
    required this.onSend,
    this.remoteReady = false,
    this.maxBytes,
    this.onStop,
  });

  final bool isSending;
  final bool remoteReady;
  final int? maxBytes;
  final VoidCallback? onStop;
  final bool isDemonstrationMode;
  final ValueChanged<String> onSend;

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final TextEditingController _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onChanged() {
    setState(() {});
  }

  bool get _tooLong {
    final limit = widget.maxBytes;
    if (limit == null) return false;
    final text = _controller.text.trim();
    return text.length > limit || utf8.encode(text).length > limit;
  }

  bool get _canSend =>
      (widget.isDemonstrationMode || widget.remoteReady) &&
      !_tooLong &&
      !widget.isSending &&
      _controller.text.trim().isNotEmpty;

  void _submit() {
    if (!_canSend) {
      return;
    }
    widget.onSend(_controller.text);
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              // Altura acotada a una línea: sin ella, el TextField con
              // maxLines: 4 dentro de un Row adopta la altura de 4 líneas
              // y expulsa al resto de la pantalla en pantallas pequeñas.
              // El texto multilínea se desplaza internamente.
              child: SizedBox(
                height: 56,
                child: TextField(
                  controller: _controller,
                  enabled: widget.isDemonstrationMode || widget.remoteReady,
                  minLines: 1,
                  maxLines: 4,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    errorText: _tooLong
                        ? 'Máximo ${widget.maxBytes} bytes'
                        : null,
                    hintText: 'Escribe un mensaje…',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (widget.onStop != null)
              FilledButton.icon(
                onPressed: widget.onStop,
                icon: const Icon(Icons.stop),
                label: const Text('Detener'),
              )
            else
              FilledButton.icon(
                onPressed: _canSend ? _submit : null,
                icon: const Icon(Icons.send),
                label: const Text('Enviar'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              ),
          ],
        ),
      ),
    );
  }
}
