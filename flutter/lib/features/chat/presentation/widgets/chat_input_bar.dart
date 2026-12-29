import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/widgets/tailwind_animations.dart';

/// The bottom input deck of the chat, copied from the PWA (VdaTab.tsx:939-1090): the photo button, suggestion
/// chips, the text box with its send button, and the big microphone button. The prescription photo goes to its own
/// screen (25 Dec 2026), so the PWA's upload button, paperclip and file strip are not here.
/// Everything is disabled while an answer is being prepared or a voice question is on its way.
class ChatInputBar extends StatefulWidget {
  const ChatInputBar({
    super.key,
    required this.lang,
    required this.enabled,
    required this.onSend,
    this.onTakePhoto,
    this.onMicTap,
    this.recording = false,
    this.inputClears = 0,
    this.onTypedSend,
  });

  final String lang;
  final bool enabled;
  final ValueChanged<String> onSend;

  /// "फोटो खींचें": opens the prescription photo screen.
  final VoidCallback? onTakePhoto;

  /// The big microphone: starts and stops a voice question (VdaTab.tsx:397-409, 1067-1088).
  final VoidCallback? onMicTap;

  /// A voice question is being recorded: the microphone turns red.
  final bool recording;

  /// Goes up when a voice question is sent; the text box is then emptied (VdaTab.tsx:361).
  final int inputClears;

  /// Called after a question is sent with the send button, so the voice rows clear (VdaTab.tsx:564-565).
  /// Not called for the suggestion chips, as in the PWA.
  final VoidCallback? onTypedSend;

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    _focus.addListener(() => setState(() {}));
  }

  @override
  void didUpdateWidget(ChatInputBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A voice question was sent: empty the text box (the PWA's setInputText(''), VdaTab.tsx:361).
    if (widget.inputClears != oldWidget.inputClears) _text.clear();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// VdaTab.tsx:557-567: the box clears at once.
  void _send() {
    final text = _text.text.trim();
    if (text.isEmpty || !widget.enabled) return;
    widget.onSend(text);
    _text.clear();
    widget.onTypedSend?.call();
  }

  @override
  Widget build(BuildContext context) {
    final hi = widget.lang == 'hi';
    final enabled = widget.enabled;
    // Chip labels from the PWA dictionary (utils/i18n.ts:53-56, 256-259). The lab-report chip is behind
    // the switched-off Reports flag, as in the PWA.
    final chips = <(IconData, Color, String)>[
      (LucideIcons.pill, VdaColors.blue400, hi ? 'मेरी दवाइयों का समय' : 'My medication schedule'),
      (LucideIcons.building2, VdaColors.amber400, hi ? 'नजदीकी सरकारी अस्पताल' : 'Nearby ABDM hospital'),
      (LucideIcons.award, VdaColors.purple400, hi ? 'आयुष्मान भारत योजना लाभ' : 'Ayushman PM-JAY coverage'),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: VdaColors.slate950.withValues(alpha: 0.95),
        border: Border(top: BorderSide(color: VdaColors.slate800.withValues(alpha: 0.8))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _DeckButton(
            key: const Key('take-photo'),
            icon: LucideIcons.camera,
            label: hi ? 'फोटो खींचें' : 'Take Photo',
            filled: true,
            enabled: enabled,
            onTap: widget.onTakePhoto,
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                for (final (icon, color, label) in chips) ...[
                  _SuggestionChip(
                    icon: icon,
                    iconColor: color,
                    label: label,
                    enabled: enabled,
                    onTap: () => widget.onSend(label),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _textBox(hi, enabled)),
              const SizedBox(width: 8),
              _MicButton(enabled: enabled, recording: widget.recording, onTap: widget.onMicTap),
            ],
          ),
        ],
      ),
    );
  }

  Widget _textBox(bool hi, bool enabled) {
    final hasText = _text.text.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: VdaColors.slate900.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _focus.hasFocus ? VdaColors.emerald500.withValues(alpha: 0.6) : VdaColors.slate800),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: const Key('chat-input'),
              controller: _text,
              focusNode: _focus,
              enabled: enabled,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              style: const TextStyle(fontSize: 12, color: Colors.white),
              decoration: InputDecoration.collapsed(
                hintText: hi ? 'संदेश लिखें या माइक दबाकर बोलें...' : 'Type a query or tap microphone...',
                hintStyle: const TextStyle(fontSize: 12, color: VdaColors.slate500),
              ),
            ),
          ),
          // The send button appears only when there is text (VdaTab.tsx:1055-1063).
          if (hasText)
            GestureDetector(
              key: const Key('chat-send'),
              onTap: enabled ? _send : null,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: VdaColors.emerald500, borderRadius: BorderRadius.circular(12)),
                child: const Icon(LucideIcons.send, size: 14, color: VdaColors.slate950),
              ),
            ),
        ],
      ),
    );
  }
}

/// The "फोटो खींचें" button (filled green), at least 48 px tall.
class _DeckButton extends StatelessWidget {
  const _DeckButton({
    super.key,
    required this.icon,
    required this.label,
    required this.filled,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool filled;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = filled ? Colors.white : VdaColors.emerald100;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: filled ? VdaColors.emerald700 : null,
            borderRadius: BorderRadius.circular(12),
            border: filled ? null : Border.all(color: VdaColors.emerald500.withValues(alpha: 0.7)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: foreground),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One suggestion chip; tapping sends its label as a normal question (VdaTab.tsx:949-984).
class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: VdaColors.slate900.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: VdaColors.slate800),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: VdaColors.slate300),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The big thumb-friendly microphone button (VdaTab.tsx:1067-1088): green with a mic, or while recording red
/// with a crossed-out mic, a red ring, a slow fade and a growing outline.
class _MicButton extends StatelessWidget {
  const _MicButton({required this.enabled, required this.recording, required this.onTap});

  final bool enabled;
  final bool recording;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Tap to speak with VDA Voice Assistant',
      button: true,
      enabled: enabled,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: GestureDetector(
          key: const Key('chat-mic'),
          onTap: enabled ? onTap : null,
          child: recording ? const _RecordingMic() : const _IdleMic(),
        ),
      ),
    );
  }
}

/// `bg-gradient-to-tr from-emerald-500 to-teal-400 ring-2 ring-emerald-400/30 shadow-xl shadow-emerald-950/60`.
class _IdleMic extends StatelessWidget {
  const _IdleMic();

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: const LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        colors: [VdaColors.emerald500, VdaColors.teal400],
      ),
      border: Border.all(color: VdaColors.emerald400.withValues(alpha: 0.3), width: 2),
      boxShadow: [
        BoxShadow(
          color: VdaColors.emerald950.withValues(alpha: 0.6),
          blurRadius: 25,
          spreadRadius: -5,
          offset: const Offset(0, 20),
        ),
      ],
    ),
    child: const Icon(LucideIcons.mic, size: 20, color: VdaColors.slate950),
  );
}

/// `bg-red-500 text-white ring-4 ring-red-500/40 shadow-red-950 animate-pulse`, with a `border-2 border-red-400
/// animate-ping opacity-75` outline 4 px outside it.
class _RecordingMic extends StatelessWidget {
  const _RecordingMic();

  @override
  Widget build(BuildContext context) => TailwindPulse(
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          key: const Key('chat-mic-recording'),
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: VdaColors.red500,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(color: VdaColors.red500.withValues(alpha: 0.4), spreadRadius: 4),
              const BoxShadow(color: VdaColors.red950, blurRadius: 25, spreadRadius: -5, offset: Offset(0, 20)),
            ],
          ),
          child: const Icon(LucideIcons.micOff, size: 20, color: Colors.white),
        ),
        Positioned(
          left: -4,
          top: -4,
          right: -4,
          bottom: -4,
          child: IgnorePointer(
            child: Opacity(
              opacity: 0.75,
              child: TailwindPing(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: VdaColors.red400, width: 2),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
