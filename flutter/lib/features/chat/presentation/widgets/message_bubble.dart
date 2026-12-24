import 'package:flutter/gestures.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/widgets/tailwind_animations.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:url_launcher/url_launcher.dart';

/// One chat message, copied from the PWA (VdaTab.tsx:680-772): the patient's bubble on the right in green,
/// Sehat Saathi's on the left in dark (red for an emergency answer), with sections, tappable links,
/// the Read Aloud button and the source label. [below] is shown under the bubble (the emergency card).
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.lang,
    this.onReadAloud,
    this.isSpeaking = false,
    this.below,
    this.shortText,
  });

  final ChatMessage message;
  final String lang;

  /// Said instead of the reply's own text and sections, when the card [below] already gives the answer in full (the
  /// backend's list of hospitals over our card with the same centres: 21 Dec review). Not in the PWA.
  final String? shortText;

  /// "सुनें": reads the message aloud, or stops it while [isSpeaking] (VdaTab.tsx:745-757).
  final VoidCallback? onReadAloud;
  final bool isSpeaking;
  final Widget? below;

  static const _sourceLabels = {
    'PRESCRIPTION': ('पर्ची से', 'From prescription'),
    'REMINDER': ('रिमाइंडर से', 'From reminder'),
    'KNOWLEDGE': ('अधिकृत जानकारी से', 'From approved guidance'),
    'PRESCRIPTION_AND_KNOWLEDGE': ('पर्ची व अधिकृत जानकारी से', 'From prescription and approved guidance'),
  };

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final hi = lang == 'hi';
    // text-xs on phones, sm:text-sm from 640 px wide.
    final fontSize = MediaQuery.sizeOf(context).width >= 640 ? 14.0 : 12.0;
    final (Color background, Color? border, Color textColor) = isUser
        ? (VdaColors.emerald600, null, Colors.white)
        : message.isEscalationTrigger
        ? (VdaColors.red950.withValues(alpha: 0.8), VdaColors.red500.withValues(alpha: 0.5), VdaColors.red100)
        : (VdaColors.slate900, VdaColors.slate800, VdaColors.slate200);
    final textStyle = TextStyle(fontSize: fontSize, height: 1.625, fontWeight: FontWeight.w500, color: textColor);
    final source = _sourceLabels[message.provenance];

    return Column(
      crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (!isUser)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _AgentBadge(hi: hi),
                const SizedBox(width: 8),
                Text(
                  message.timestamp,
                  style: const TextStyle(fontSize: 10, color: VdaColors.slate500, fontFamily: vdaMonoFont),
                ),
              ],
            ),
          ),
        LayoutBuilder(
          builder: (context, constraints) => ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.85),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: background,
                border: border == null ? null : Border.all(color: border),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isUser ? 16 : 0),
                  bottomRight: Radius.circular(isUser ? 0 : 16),
                ),
                boxShadow: isUser
                    ? const [
                        BoxShadow(color: VdaColors.emerald950, blurRadius: 6, spreadRadius: -1, offset: Offset(0, 4)),
                      ]
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.attachment case final attachment?) _AttachmentPreview(attachment: attachment),
                  Text(shortText ?? message.textFor(lang), style: textStyle),
                  if (shortText == null)
                    for (final section in message.sections) _SectionBlock(section: section, textStyle: textStyle),
                  if (!isUser)
                    Container(
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.only(top: 8),
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: VdaColors.slate800.withValues(alpha: 0.8))),
                      ),
                      child: Row(
                        children: [
                          _ReadAloudButton(hi: hi, isSpeaking: isSpeaking, onTap: onReadAloud),
                          const Spacer(),
                          if (source != null)
                            Flexible(
                              child: Text(
                                hi ? source.$1 : source.$2,
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 10, color: VdaColors.slate500),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (below != null) ...[const SizedBox(height: 4), below!],
      ],
    );
  }
}

/// The small "सेहत साथी" pill above every Sehat Saathi message (VdaTab.tsx:573-577).
class _AgentBadge extends StatelessWidget {
  const _AgentBadge({required this.hi});

  final bool hi;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: VdaColors.teal500.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: VdaColors.teal500.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.sparkles, size: 12, color: VdaColors.teal400),
          const SizedBox(width: 4),
          Text(
            hi ? 'सेहत साथी' : 'Sehat Saathi',
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: VdaColors.teal400),
          ),
        ],
      ),
    );
  }
}

/// One answer section: bold title, body with tappable links, bullet list (VdaTab.tsx:730-742).
class _SectionBlock extends StatelessWidget {
  const _SectionBlock({required this.section, required this.textStyle});

  final ChatSection section;
  final TextStyle textStyle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (section.title != null)
            Text(
              section.title!,
              style: textStyle.copyWith(fontWeight: FontWeight.w600, color: VdaColors.slate100),
            ),
          if (section.body != null) ...[
            const SizedBox(height: 4),
            _LinkifiedText(text: section.body!, style: textStyle),
          ],
          if (section.bullets.isNotEmpty) ...[
            const SizedBox(height: 4),
            for (final bullet in section.bullets)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 20,
                      child: Text('•', textAlign: TextAlign.center, style: textStyle),
                    ),
                    Expanded(child: Text(bullet, style: textStyle)),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Text in which web links are tappable and open in the phone's browser, shown without "https://"
/// (PWA `withTappableLinks`, VdaTab.tsx:20-30).
class _LinkifiedText extends StatefulWidget {
  const _LinkifiedText({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  State<_LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<_LinkifiedText> {
  static final RegExp _url = RegExp(r'(https?://[^\s]+)');
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();

    final spans = <InlineSpan>[];
    var start = 0;
    for (final match in _url.allMatches(widget.text)) {
      if (match.start > start) spans.add(TextSpan(text: widget.text.substring(start, match.start)));
      final url = match.group(0)!;
      final recognizer = TapGestureRecognizer()
        ..onTap = () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      _recognizers.add(recognizer);
      spans.add(
        TextSpan(
          text: url.replaceFirst(RegExp(r'^https?://'), ''),
          recognizer: recognizer,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: VdaColors.emerald400,
            decoration: TextDecoration.underline,
            decorationColor: VdaColors.emerald400,
          ),
        ),
      );
      start = match.end;
    }
    if (start < widget.text.length) spans.add(TextSpan(text: widget.text.substring(start)));
    return Text.rich(TextSpan(style: widget.style, children: spans));
  }
}

/// "सुनें (बोलकर पढ़ें)" / "आवाज रोकें" under each Sehat Saathi message (VdaTab.tsx:745-757). It pulses while
/// the message is being read.
class _ReadAloudButton extends StatelessWidget {
  const _ReadAloudButton({required this.hi, required this.isSpeaking, required this.onTap});

  final bool hi;
  final bool isSpeaking;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final button = GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isSpeaking ? VdaColors.emerald500 : VdaColors.slate800,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSpeaking ? LucideIcons.volumeX : LucideIcons.volume2,
              size: 14,
              color: isSpeaking ? VdaColors.slate950 : VdaColors.emerald400,
            ),
            const SizedBox(width: 6),
            Text(
              isSpeaking ? (hi ? 'आवाज रोकें' : 'Stop Reading') : (hi ? 'सुनें (बोलकर पढ़ें)' : 'Read Aloud'),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isSpeaking ? VdaColors.slate950 : VdaColors.slate300,
              ),
            ),
          ],
        ),
      ),
    );
    return isSpeaking ? TailwindPulse(child: button) : button;
  }
}

/// The file inside the patient's bubble: a 48 px thumbnail or a file icon, the name and a type badge
/// (VdaTab.tsx:708-724).
class _AttachmentPreview extends StatelessWidget {
  const _AttachmentPreview({required this.attachment});

  final ChatAttachment attachment;

  @override
  Widget build(BuildContext context) {
    final preview = attachment.previewBytes;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: VdaColors.slate950.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: VdaColors.slate700.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (attachment.isImage && preview != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 48,
                height: 48,
                foregroundDecoration: BoxDecoration(
                  border: Border.all(color: VdaColors.slate700),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Image.memory(preview, fit: BoxFit.cover, semanticLabel: 'Prescription'),
              ),
            )
          else
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: VdaColors.emerald500.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(LucideIcons.fileText, size: 20, color: VdaColors.emerald400),
            ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  attachment.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w700,
                    color: VdaColors.slate100,
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: VdaColors.slate800, borderRadius: BorderRadius.circular(4)),
                  child: Text(
                    attachment.type,
                    style: const TextStyle(fontSize: 10, fontFamily: vdaMonoFont, color: VdaColors.slate300),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
