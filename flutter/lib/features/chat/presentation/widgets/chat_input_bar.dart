import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/widgets/tailwind_animations.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_file_rules.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

/// The bottom input deck of the chat, copied from the PWA (VdaTab.tsx:939-1090): photo and upload buttons,
/// suggestion chips, the text box with its send button, and the big microphone button.
/// Everything is disabled while an answer is being prepared or a voice question is on its way.
class ChatInputBar extends StatefulWidget {
  const ChatInputBar({
    super.key,
    required this.lang,
    required this.enabled,
    required this.onSend,
    this.onTakePhoto,
    this.cameraOpening = false,
    this.cameraError,
    this.onCloseCameraError,
    this.reviewPhoto,
    this.onPickPrescription,
    this.onSendPrescription,
    this.onMicTap,
    this.recording = false,
    this.inputClears = 0,
    this.onTypedSend,
  });

  final String lang;
  final bool enabled;
  final ValueChanged<String> onSend;

  /// Opens the camera for "फोटो खींचें" (VdaTab.tsx:511-530, 941-943).
  final VoidCallback? onTakePhoto;

  /// The camera is opening: the button reads "कैमरा खुल रहा है…" and is disabled (VdaTab.tsx:941-942).
  final bool cameraOpening;

  /// A camera problem, shown in the same red strip as a file problem (the PWA has one `attachmentError`).
  final String? cameraError;

  /// Clears [cameraError]: the strip's X, and choosing a file, clear it (VdaTab.tsx:460, 1017-1019).
  final VoidCallback? onCloseCameraError;

  /// The photo in the review screen. A new one clears a chosen file and the red strip (VdaTab.tsx:505-508).
  final PrescriptionFile? reviewPhoto;

  /// Opens the file chooser for "पर्ची अपलोड करें" and the paperclip (VdaTab.tsx:944-946, 1037-1045).
  final Future<PickedPrescription?> Function()? onPickPrescription;

  /// Sends the chosen file with the typed text, or "[Prescription Attachment: <name>]" when nothing was typed.
  final void Function(PrescriptionFile file, String text)? onSendPrescription;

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

  /// The checked file waiting to be sent, shown in the file strip (VdaTab.tsx:987-1013).
  PrescriptionFile? _selectedFile;

  /// The red strip for a file that cannot be sent (VdaTab.tsx:1015-1022).
  String? _attachmentError;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    _focus.addListener(() => setState(() {}));
  }

  @override
  void didUpdateWidget(ChatInputBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final photo = widget.reviewPhoto;
    // build always follows didUpdateWidget, so no setState is needed.
    if (photo != null && !identical(photo, oldWidget.reviewPhoto)) {
      _selectedFile = null;
      _attachmentError = null;
    }
    // A voice question was sent: empty the text box (the PWA's setInputText(''), VdaTab.tsx:361).
    if (widget.inputClears != oldWidget.inputClears) _text.clear();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// VdaTab.tsx:511-515: a new attempt clears the red strip.
  void _takePhoto() {
    setState(() => _attachmentError = null);
    widget.onTakePhoto?.call();
  }

  /// The strip's X clears the one error slot, whichever step set it.
  void _closeError() {
    setState(() => _attachmentError = null);
    widget.onCloseCameraError?.call();
  }

  /// VdaTab.tsx:557-567. The file is sent without waiting, and the box and strip clear at once.
  void _send() {
    final text = _text.text.trim();
    final file = _selectedFile;
    if ((text.isEmpty && file == null) || !widget.enabled) return;
    if (file != null) {
      widget.onSendPrescription?.call(file, text.isNotEmpty ? text : '[Prescription Attachment: ${file.name}]');
    } else {
      widget.onSend(text);
    }
    _text.clear();
    setState(() => _selectedFile = null);
    widget.onTypedSend?.call();
  }

  /// VdaTab.tsx:459-483: check the type, then the size, then keep the file.
  /// KNOWN ISSUE #45 (copied): a rejected file does not clear a file chosen earlier.
  Future<void> _pickPrescription() async {
    final pick = widget.onPickPrescription;
    if (pick == null) return;
    setState(() => _attachmentError = null);
    widget.onCloseCameraError?.call();
    final picked = await pick();
    if (picked == null || !mounted) return;
    // PARITY TODO (reports, switched off): clear the active report here (VdaTab.tsx:463).
    final error = prescriptionFileError(mimeType: picked.mimeType, size: picked.size, lang: widget.lang);
    if (error != null) {
      setState(() => _attachmentError = error);
      return;
    }
    final bytes = await picked.readBytes();
    if (!mounted) return;
    setState(() => _selectedFile = PrescriptionFile(bytes: bytes, name: picked.name, mimeType: picked.mimeType));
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
          Row(
            children: [
              Expanded(
                child: _DeckButton(
                  key: const Key('take-photo'),
                  icon: LucideIcons.camera,
                  label: widget.cameraOpening
                      ? (hi ? 'कैमरा खुल रहा है…' : 'Opening camera…')
                      : (hi ? 'फोटो खींचें' : 'Take Photo'),
                  filled: true,
                  enabled: enabled && !widget.cameraOpening,
                  onTap: _takePhoto,
                ),
              ),
              // Shown only when a file chooser is given: the chat itself no longer uploads prescriptions.
              if (widget.onPickPrescription != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _DeckButton(
                    icon: LucideIcons.upload,
                    label: hi ? 'पर्ची अपलोड करें' : 'Upload Prescription',
                    filled: false,
                    enabled: enabled,
                    onTap: _pickPrescription,
                  ),
                ),
              ],
            ],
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
          if (_selectedFile case final file?) ...[
            const SizedBox(height: 8),
            _SelectedFileStrip(file: file, onRemove: () => setState(() => _selectedFile = null)),
          ],
          if (widget.cameraError ?? _attachmentError case final error?) ...[
            const SizedBox(height: 8),
            _AttachmentErrorStrip(message: error, onClose: _closeError),
          ],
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
    final hasText = _text.text.trim().isNotEmpty || _selectedFile != null;
    final selectedName = _selectedFile?.name;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: VdaColors.slate900.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _focus.hasFocus ? VdaColors.emerald500.withValues(alpha: 0.6) : VdaColors.slate800),
      ),
      child: Row(
        children: [
          GestureDetector(
            key: const Key('chat-attach'),
            onTap: enabled ? _pickPrescription : null,
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(LucideIcons.paperclip, size: 16, color: VdaColors.slate400),
            ),
          ),
          const SizedBox(width: 6),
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
                // KNOWN ISSUE #40 (copied): "Ask about …" is English only.
                hintText: selectedName != null
                    ? 'Ask about $selectedName...'
                    : hi
                    ? 'संदेश लिखें या माइक दबाकर बोलें...'
                    : 'Type a query or tap microphone...',
                hintStyle: const TextStyle(fontSize: 12, color: VdaColors.slate500),
              ),
            ),
          ),
          // The send button appears only when there is text or a file (VdaTab.tsx:1055-1063).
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

/// "फोटो खींचें" (filled green) and "पर्ची अपलोड करें" (outlined) buttons, at least 48 px tall.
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

/// The chosen file above the input row: thumbnail or file icon, name, "123.4 KB • JPEG" and an X
/// (VdaTab.tsx:987-1013).
class _SelectedFileStrip extends StatelessWidget {
  const _SelectedFileStrip({required this.file, required this.onRemove});

  final PrescriptionFile file;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('selected-file'),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: VdaColors.slate900,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: VdaColors.emerald500.withValues(alpha: 0.4)),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 15, offset: Offset(0, 10), spreadRadius: -3)],
      ),
      child: Row(
        children: [
          if (file.isImage)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 36,
                height: 36,
                foregroundDecoration: BoxDecoration(
                  border: Border.all(color: VdaColors.slate700),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Image.memory(file.bytes, fit: BoxFit.cover, semanticLabel: 'Preview'),
              ),
            )
          else
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: VdaColors.emerald500.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(LucideIcons.fileText, size: 16, color: VdaColors.emerald400),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w700,
                    color: VdaColors.slate200,
                  ),
                ),
                Text(
                  prescriptionFileSizeLine(file.size, file.mimeType),
                  style: const TextStyle(fontSize: 10, height: 15 / 10, color: VdaColors.slate400),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Remove attachment', // English only, as in the PWA
            excludeSemantics: true,
            child: GestureDetector(
              key: const Key('remove-file'),
              onTap: onRemove,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: VdaColors.slate800, borderRadius: BorderRadius.circular(8)),
                child: const Icon(LucideIcons.x, size: 14, color: VdaColors.slate400),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The red strip for a file that cannot be sent, with an X (VdaTab.tsx:1015-1022).
class _AttachmentErrorStrip extends StatelessWidget {
  const _AttachmentErrorStrip({required this.message, required this.onClose});

  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: VdaColors.red950.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: VdaColors.red500.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontSize: 12, height: 16 / 12, color: VdaColors.red300),
              ),
            ),
            GestureDetector(
              key: const Key('close-attachment-error'),
              onTap: onClose,
              child: const Icon(LucideIcons.x, size: 14, color: VdaColors.red400),
            ),
          ],
        ),
      ),
    );
  }
}
