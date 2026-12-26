import 'dart:async';

import 'package:castlearq_mobile/src/features/chat/application/chat_controller.dart';
import 'package:castlearq_mobile/src/features/chat/domain/inference_provider.dart';
import 'package:castlearq_mobile/src/features/chat/infrastructure/mock_inference_provider.dart';
import 'package:castlearq_mobile/src/features/chat/presentation/widgets/composer.dart';
import 'package:castlearq_mobile/src/features/chat/presentation/widgets/connection_banner.dart';
import 'package:castlearq_mobile/src/features/chat/presentation/widgets/empty_state.dart';
import 'package:castlearq_mobile/src/features/chat/presentation/widgets/error_banner.dart';
import 'package:castlearq_mobile/src/features/chat/presentation/widgets/message_bubble.dart';
import 'package:castlearq_mobile/src/features/chat/presentation/widgets/typing_indicator.dart';
import 'package:castlearq_mobile/src/features/home/home_screen.dart';
import 'package:castlearq_mobile/src/features/settings/application/theme_controller.dart';
import 'package:castlearq_mobile/src/features/workstation/application/pairing_controller.dart';
import 'package:castlearq_mobile/src/features/workstation/infrastructure/android_lan_transport.dart';
import 'package:castlearq_mobile/src/features/workstation/infrastructure/pairing_platform.dart';
import 'package:castlearq_mobile/src/features/settings/presentation/appearance_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Pantalla principal de chat. Posee y libera su [ChatController].
class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    this.provider,
    this.createPairing,
    required this.themeController,
  });

  final InferenceProvider? provider;
  final PairingController Function()? createPairing;
  final ThemeController themeController;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  StreamSubscription<bool>? _network;
  late final ChatController _controller;
  late final PairingController _pairing;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pairing =
        widget.createPairing?.call() ??
        PairingController(AndroidPairingPlatform(), AndroidLanTransport());
    unawaited(_pairing.start());
    _watchNetwork();
    _controller = ChatController(
      provider: widget.provider ?? MockInferenceProvider(),
    );
    _controller.addListener(_scrollToBottom);
  }

  void _watchNetwork() {
    _network ??= AndroidLanTransport.networkChanges.listen(
      _pairing.networkChanged,
      // La comprobación HTTPS manual sigue disponible si falla el observador.
      onError: (Object _) {},
    );
  }

  void _stopWatching() {
    unawaited(_network?.cancel());
    _network = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _watchNetwork();
      unawaited(_pairing.resume());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _stopWatching();
      _pairing.suspend();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopWatching();
    _pairing.dispose();
    _controller.removeListener(_scrollToBottom);
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  void _openWorkstation(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => HomeScreen(pairing: _pairing)),
    );
  }

  void _openAppearance(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            AppearanceScreen(themeController: widget.themeController),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chat'),
        actions: [
          IconButton(
            icon: const Icon(Icons.desktop_windows_outlined),
            tooltip: 'Workstation',
            onPressed: () => _openWorkstation(context),
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Apariencia',
            onPressed: () => _openAppearance(context),
          ),
        ],
      ),
      // Altura acotada para los banners: con escalado de texto alto su
      // altura natural puede superar toda la pantalla y expulsar al
      // composer. Cada banner se desplaza internamente si no cabe, sin
      // ocultar ningún texto y sin desbordar la columna.
      body: LayoutBuilder(
        builder: (context, constraints) {
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final conversation = _controller.conversation;
              final isDemonstrationMode = _controller.isDemonstrationMode;
              return Column(
                children: [
                  _BoundedBanner(
                    maxHeight: _controller.errorMessage != null
                        ? constraints.maxHeight * 0.3
                        : constraints.maxHeight * 0.4,
                    child: ListenableBuilder(
                      listenable: _pairing,
                      builder: (_, _) => ConnectionBanner(
                        stage: _pairing.stage,
                        onOpen: () => _openWorkstation(context),
                        isDemonstrationMode: isDemonstrationMode,
                      ),
                    ),
                  ),
                  if (_controller.errorMessage != null)
                    _BoundedBanner(
                      // El error lleva acción (Reintentar): se le reserva
                      // más altura que al banner informativo.
                      maxHeight: constraints.maxHeight * 0.35,
                      child: ErrorBanner(
                        message: _controller.errorMessage!,
                        onRetry: _controller.retry,
                      ),
                    ),
                  Expanded(
                    child: conversation.isEmpty
                        ? const EmptyState()
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount:
                                conversation.messages.length +
                                (_controller.isSending ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index < conversation.messages.length) {
                                return MessageBubble(
                                  message: conversation.messages[index],
                                  isSimulated: isDemonstrationMode,
                                );
                              }
                              return const TypingIndicator();
                            },
                          ),
                  ),
                  Composer(
                    isSending: _controller.isSending,
                    isDemonstrationMode: isDemonstrationMode,
                    onSend: _controller.send,
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Banner con altura máxima: si su contenido natural no cabe, se
/// desplaza internamente en lugar de desbordar la columna principal.
class _BoundedBanner extends StatelessWidget {
  const _BoundedBanner({required this.maxHeight, required this.child});

  final double maxHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(child: child),
    );
  }
}
