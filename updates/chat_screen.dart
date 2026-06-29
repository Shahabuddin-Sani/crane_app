// lib/features/chat/chat_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../shared/models/settings_model.dart';
import '../../shared/widgets/module_topbar.dart';
import '../../shared/widgets/metrics_row.dart';
import '../../shared/widgets/model_path_picker.dart';
import '../../shared/models/chat_message.dart';
import 'chat_view_model.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _send(ChatViewModel vm) {
    final text = _inputController.text.trim();
    if (text.isEmpty || vm.isStreaming) return;
    _inputController.clear();
    vm.send(text);
    _scheduleScrollToBottom();
  }

  void _scheduleScrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 200,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ChatViewModel>();
    final settings = context.watch<SettingsModel>();
    final cc = Theme.of(context).extension<CraneColors>()!;

    // Sync model path from settings into VM
    if (vm.modelPath != settings.llmModelPath) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        vm.modelPath = settings.llmModelPath;
      });
    }

    // Auto-scroll when new content arrives
    if (vm.isStreaming) _scheduleScrollToBottom();

    return Column(
      children: [
        ModuleTopbar(
          title: 'LLM chat',
          subtitle: vm.modelPath.isNotEmpty
              ? vm.modelPath.split('/').last
              : 'No model selected',
          status: vm.status,
          trailing: [
            IconButton(
              tooltip: 'Clear conversation',
              icon: const Icon(Icons.delete_sweep_outlined, size: 18),
              onPressed: vm.messages.isEmpty ? null : vm.clearHistory,
            ),
          ],
        ),

        // Metrics strip
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: MetricsRow(status: vm.status),
        ),

        // Model path picker
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: ModelPathPicker(
            label: 'LLM',
            currentPath: settings.llmModelPath,
            onPathSelected: (p) {
              settings.setLlmModelPath(p);
              vm.modelPath = p;
            },
          ),
        ),

        // Error banner
        if (vm.errorMessage != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFCEBEB),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFF09595), width: 0.5),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded,
                      size: 15, color: Color(0xFFA32D2D)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(vm.errorMessage!,
                        style: const TextStyle(fontSize: 12, color: Color(0xFFA32D2D))),
                  ),
                  GestureDetector(
                    onTap: vm.clearError,
                    child: const Icon(Icons.close, size: 14, color: Color(0xFFA32D2D)),
                  ),
                ],
              ),
            ),
          ),

        // Chat messages
        Expanded(
          child: vm.messages.isEmpty
              ? _EmptyState(onExampleTap: (t) {
                  _inputController.text = t;
                  _send(vm);
                })
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: vm.messages.length,
                  itemBuilder: (ctx, i) {
                    final msg = vm.messages[i];
                    final isLast = i == vm.messages.length - 1;
                    return _MessageBubble(
                      message: msg,
                      isStreaming: vm.isStreaming && isLast && msg.isAssistant,
                    );
                  },
                ),
        ),

        // Input bar
        _InputBar(
          controller: _inputController,
          focusNode: _focusNode,
          isStreaming: vm.isStreaming,
          onSend: () => _send(vm),
          onStop: vm.stopGeneration,
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final bool isStreaming;

  const _MessageBubble({required this.message, required this.isStreaming});

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;
    final isUser = message.isUser;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            _Avatar(label: '🦩', isAssistant: true),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: GestureDetector(
              onLongPress: () {
                Clipboard.setData(ClipboardData(text: message.content));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Copied to clipboard'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                decoration: BoxDecoration(
                  color: isUser ? cc.userBubble : cc.assistBubble,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(isUser ? 10 : 4),
                    topRight: Radius.circular(isUser ? 4 : 10),
                    bottomLeft: const Radius.circular(10),
                    bottomRight: const Radius.circular(10),
                  ),
                  border: Border.all(color: cc.border, width: 0.5),
                ),
                child: isUser
                    ? Text(message.content,
                        style: Theme.of(context).textTheme.bodyMedium)
                    : message.content.isEmpty && isStreaming
                        ? _TypingIndicator()
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              MarkdownBody(
                                data: message.content,
                                styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context))
                                    .copyWith(
                                  p: Theme.of(context).textTheme.bodyMedium,
                                  code: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                        fontFamily: 'monospace',
                                        fontSize: 12,
                                        backgroundColor: cc.metricCard,
                                      ),
                                ),
                              ),
                              if (isStreaming) ...[
                                const SizedBox(height: 4),
                                _BlinkingCursor(),
                              ],
                            ],
                          ),
              ),
            ),
          ),
          if (isUser) ...[
            const SizedBox(width: 8),
            _Avatar(label: 'you', isAssistant: false),
          ],
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String label;
  final bool isAssistant;

  const _Avatar({required this.label, required this.isAssistant});

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;
    return Container(
      width: 26, height: 26,
      decoration: BoxDecoration(
        color: isAssistant ? cc.green50 : Theme.of(context).colorScheme.surface,
        shape: BoxShape.circle,
        border: Border.all(
          color: isAssistant ? cc.green100 : cc.border,
          width: 0.5,
        ),
      ),
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            fontSize: isAssistant ? 13 : 9,
            color: isAssistant ? cc.green600 : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ),
    );
  }
}

class _BlinkingCursor extends StatefulWidget {
  @override
  State<_BlinkingCursor> createState() => _BlinkingCursorState();
}

class _BlinkingCursorState extends State<_BlinkingCursor>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 800));
    _anim = Tween(begin: 1.0, end: 0.0).animate(_ctrl);
    _ctrl.repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _anim,
      child: Container(
        width: 2, height: 14,
        decoration: BoxDecoration(
          color: Theme.of(context).extension<CraneColors>()!.green400,
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    );
  }
}

class _TypingIndicator extends StatefulWidget {
  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator>
    with TickerProviderStateMixin {
  late List<AnimationController> _ctrls;

  @override
  void initState() {
    super.initState();
    _ctrls = List.generate(
        3,
        (i) => AnimationController(
            vsync: this, duration: const Duration(milliseconds: 600))
          ..repeat(reverse: true, period: Duration(milliseconds: 600 + i * 150)));
  }

  @override
  void dispose() {
    for (final c in _ctrls) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(3, (i) {
        return AnimatedBuilder(
          animation: _ctrls[i],
          builder: (_, __) => Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            width: 5, height: 5,
            decoration: BoxDecoration(
              color: cc.green400.withValues(alpha: 0.4 + 0.6 * _ctrls[i].value),
              shape: BoxShape.circle,
            ),
          ),
        );
      }),
    );
  }
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isStreaming;
  final VoidCallback onSend;
  final VoidCallback onStop;

  const _InputBar({
    required this.controller,
    required this.focusNode,
    required this.isStreaming,
    required this.onSend,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      decoration: BoxDecoration(
        color: cc.inputBarBg,
        border: Border(top: BorderSide(color: cc.border, width: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: KeyboardListener(
              focusNode: FocusNode(),
              onKeyEvent: (event) {
                if (event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.enter &&
                    !HardwareKeyboard.instance.isShiftPressed) {
                  onSend();
                }
              },
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                minLines: 1,
                maxLines: 6,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  hintText: 'Ask anything — running on your hardware…',
                  hintStyle: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.35),
                  ),
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: isStreaming
                ? _ActionButton(
                    key: const ValueKey('stop'),
                    onTap: onStop,
                    child: const Icon(Icons.stop_rounded, color: Colors.white, size: 18),
                    color: const Color(0xFFD85A30),
                  )
                : _ActionButton(
                    key: const ValueKey('send'),
                    onTap: onSend,
                    child: const Icon(Icons.send_rounded, color: Colors.white, size: 17),
                    color: const Color(0xFF1D9E75),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final Widget child;
  final Color color;
  final VoidCallback onTap;

  const _ActionButton({
    super.key,
    required this.child,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 36, height: 36,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Center(child: child),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final ValueChanged<String> onExampleTap;

  const _EmptyState({required this.onExampleTap});

  static const _examples = [
    'Explain Rust\'s ownership model',
    'Write a recursive Fibonacci in Dart',
    'What is attention in a transformer?',
    'Summarise the key ideas of stoicism',
  ];

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('🦩', style: const TextStyle(fontSize: 40)),
          const SizedBox(height: 12),
          Text('Running on your hardware',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  )),
          const SizedBox(height: 4),
          Text('No data leaves your device',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.45),
                  )),
          const SizedBox(height: 24),
          Wrap(
            spacing: 8, runSpacing: 8,
            alignment: WrapAlignment.center,
            children: _examples
                .map((e) => ActionChip(
                      label: Text(e, style: const TextStyle(fontSize: 12)),
                      onPressed: () => onExampleTap(e),
                      backgroundColor: cc.green50,
                      side: BorderSide(color: cc.green100, width: 0.5),
                      labelStyle: TextStyle(color: cc.green600),
                    ))
                .toList(),
          ),
        ],
      ),
    );
  }
}
