import 'package:material_ui/material_ui.dart';

/// Campo de composición. Posee y libera su [TextEditingController].
/// Solo envía si hay contenido, no hay envío en curso y el modo
/// demostración está activo.
class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.isSending,
    required this.isDemonstrationMode,
    required this.onSend,
  });

  final bool isSending;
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

  bool get _canSend =>
      widget.isDemonstrationMode &&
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
                  minLines: 1,
                  maxLines: 4,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(
                    hintText: 'Escribe un mensaje…',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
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
