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

import '../domain/message.dart';
import '../domain/remote_inference.dart';
import 'widgets/remote_panel.dart';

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
      remote: _pairing.remote,
      provider: widget.provider ?? MockInferenceProvider(),
    );
    _controller.addListener(_scrollToBottom);
    _controller.draftRevision.addListener(_scrollToBottom);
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
    _controller.draftRevision.removeListener(_scrollToBottom);
    _controller.removeListener(_scrollToBottom);
    _controller.dispose();
    _pairing.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  bool _follow = true;
  bool _scheduled = false;
  void _scrollToBottom() {
    if (!_follow || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || !_follow || !_scrollController.hasClients) return;
      final position = _scrollController.position;
      if (position.extentAfter > 0) {
        _scrollController.jumpTo(position.maxScrollExtent);
      }
    });
  }

  Future<void> _mode() async {
    FocusScope.of(context).unfocus();
    final real = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(
                  'Modo de chat',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.offline_bolt_outlined),
                title: const Text('Demostración local'),
                subtitle: Text(
                  _pairing.remote.holdsAccess
                      ? 'Cierra la sesión real antes de cambiar de modo.'
                      : 'Respuestas simuladas en este teléfono.',
                ),
                selected: !_controller.real,
                enabled: !_pairing.remote.holdsAccess && !_controller.isSending,
                onTap: () => Navigator.pop(sheet, false),
              ),
              ListTile(
                leading: const Icon(Icons.desktop_windows_outlined),
                title: const Text('Chat real'),
                subtitle: const Text(
                  'Envía los mensajes al modelo de tu workstation por LAN v2.',
                ),
                selected: _controller.real,
                enabled: !_controller.isSending,
                onTap: () => Navigator.pop(sheet, true),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || real == null) return;
    _follow = true;
    await _controller.selectMode(real);
  }

  Widget _messages(bool demo) {
    final chat = _controller;
    final messages = chat.conversation.messages;
    final pending = chat.pending;
    if (messages.isEmpty && pending == null) {
      if (!chat.real) return const EmptyState();
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Text(
            chat.canSend ? 'Escribe el primer mensaje de esta sesión.' : 'El chat real usa una sesión de Core. Los mensajes quedan en memoria mientras la app esté abierta.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: (event) {
        if (event.dragDetails != null || !_follow) {
          _follow = event.metrics.extentAfter < 36;
        }
        return false;
      },
      child: ListView.builder(
        key: ValueKey((chat.real, chat.generation)),
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount:
            messages.length +
            (pending != null
                ? 2
                : chat.isSending
                ? 1
                : 0),
        itemBuilder: (context, index) {
          if (index < messages.length) {
            return MessageBubble(message: messages[index], isSimulated: demo);
          }
          if (pending == null) return const TypingIndicator();
          if (index == messages.length) {
            return MessageBubble(
              message: pending,
              isSimulated: false,
              provisional: true,
            );
          }
          return ValueListenableBuilder<int>(
            valueListenable: chat.draftRevision,
            builder: (_, _, _) {
              final draft = chat.draft;
              if (draft.isEmpty) return const SizedBox.shrink();
              return MessageBubble(
                isSimulated: false,
                provisional: true,
                message: Message(
                  id: pending.id,
                  role: MessageRole.assistant,
                  text: draft,
                  sentAt: pending.sentAt,
                  status: MessageStatus.accepted,
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _openWorkstation(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            HomeScreen(pairing: _pairing, realChat: _controller.real),
      ),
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
        title: ListenableBuilder(
          listenable: _controller,
          builder: (_, _) => Text(
            _controller.real ? 'Chat real' : 'Chat',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.swap_horiz),
            tooltip: 'Modo de chat',
            onPressed: _mode,
          ),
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
              final remote = _pairing.remote;
              final canStop =
                  remote.hasPendingTurn &&
                  {
                    RemoteStage.waiting,
                    RemoteStage.generating,
                    RemoteStage.interrupted,
                  }.contains(remote.stage) &&
                  _pairing.stage == PairingStage.connected;
              final isDemonstrationMode = _controller.isDemonstrationMode;
              return Column(
                children: [
                  _BoundedBanner(
                    maxHeight: _controller.errorMessage != null
                        ? constraints.maxHeight * 0.3
                        : constraints.maxHeight * 0.4,
                    child: ListenableBuilder(
                      listenable: _pairing,
                      builder: (_, _) => _controller.real
                          ? RemotePanel(
                              chat: _controller,
                              pairing: _pairing,
                              openWorkstation: () => _openWorkstation(context),
                            )
                          : ConnectionBanner(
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
                  Expanded(child: _messages(isDemonstrationMode)),
                  Composer(
                    key: ValueKey((
                      _controller.real,
                      _controller.generation,
                      'composer',
                    )),
                    remoteReady: _controller.real && _controller.canSend,
                    maxBytes: _controller.real
                        ? remote.limits?.maxMessageBytes
                        : null,
                    onStop: canStop ? _controller.stop : null,
                    isSending: _controller.isSending,
                    isDemonstrationMode: isDemonstrationMode,
                    onSend: (text) {
                      if (_controller.real) FocusScope.of(context).unfocus();
                      _follow = true;
                      unawaited(_controller.send(text));
                    },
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
