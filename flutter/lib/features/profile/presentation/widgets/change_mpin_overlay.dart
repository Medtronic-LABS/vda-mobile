import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/widgets/input_box.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_rules.dart';
import 'package:sehat_saathi/features/auth/presentation/auth_texts.dart';

/// "MPIN बदलें": the current MPIN, the new one twice (`POST /rx/patient/mpin`). Over the Profile tab, like the
/// edit form. The server signs the patient out on every phone when the MPIN changes; the app then signs in again
/// with the new MPIN by itself, so the patient stays signed in here.
class ChangeMpinOverlay extends ConsumerStatefulWidget {
  const ChangeMpinOverlay({super.key, required this.texts, required this.onClose, required this.onChanged});

  final Map<String, String> texts;
  final VoidCallback onClose;

  /// The MPIN changed (the overlay closes itself first).
  final VoidCallback onChanged;

  @override
  ConsumerState<ChangeMpinOverlay> createState() => _ChangeMpinOverlayState();
}

class _ChangeMpinOverlayState extends ConsumerState<ChangeMpinOverlay> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  final _currentFocus = FocusNode();
  final _nextFocus = FocusNode();
  final _confirmFocus = FocusNode();
  bool _busy = false;
  String? _error;

  Map<String, String> get t => widget.texts;

  @override
  void dispose() {
    for (final controller in [_current, _next, _confirm]) {
      controller.dispose();
    }
    for (final focus in [_currentFocus, _nextFocus, _confirmFocus]) {
      focus.dispose();
    }
    super.dispose();
  }

  void _close() {
    _current.clear();
    _next.clear();
    _confirm.clear();
    setState(() => _error = null);
    widget.onClose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final hi = ref.read(languageProvider) == 'hi';
    final chime = ref.read(chimePlayerProvider);
    final current = _current.text;
    final next = _next.text;
    String? problem;
    if (mpinProblem(current) == AuthFailure.mpinLength) {
      problem = authFailureText(AuthFailure.mpinLength, hi: hi);
    } else if (mpinProblem(next) case final failure?) {
      problem = authFailureText(failure, hi: hi);
    } else if (next != _confirm.text) {
      problem = t['mpinMismatch'];
    } else if (next == current) {
      problem = t['mpinSame'];
    }
    if (problem != null) {
      setState(() => _error = problem);
      chime.play('error'); // KNOWN ISSUE #4 (copied): plays the success tone.
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).changeMpin(current, next);
      chime.play('success');
      if (!mounted) return;
      _close();
      widget.onChanged();
    } catch (error) {
      if (mounted) setState(() => _error = authErrorText(error, hi: hi));
      chime.play('error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: ColoredBox(
          color: VdaColors.slate950.withValues(alpha: 0.95),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 448),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(),
                    if (error != null) ...[
                      const SizedBox(height: 16),
                      Semantics(
                        liveRegion: true,
                        child: Container(
                          key: const Key('change-mpin-error'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: VdaColors.red950.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: VdaColors.red500.withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            error,
                            style: const TextStyle(fontSize: 12, height: 1.4, color: VdaColors.red300),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    _field(t['currentMpin']!, _current, _currentFocus, 'change-mpin-current'),
                    const SizedBox(height: 12),
                    _field(t['newMpin']!, _next, _nextFocus, 'change-mpin-new'),
                    const SizedBox(height: 12),
                    _field(t['confirmMpin']!, _confirm, _confirmFocus, 'change-mpin-confirm', last: true),
                    const SizedBox(height: 20),
                    _saveButton(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      padding: const EdgeInsets.only(bottom: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: VdaColors.slate800)),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.keyRound, size: 16, color: VdaColors.emerald400),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              t['changeMpin']!,
              style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ),
          Semantics(
            button: true,
            child: GestureDetector(
              key: const Key('change-mpin-cancel'),
              onTap: _busy ? null : _close,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: VdaColors.slate800, borderRadius: BorderRadius.circular(8)),
                child: Text(
                  t['cancel']!,
                  style: const TextStyle(fontSize: 12, height: 16 / 12, color: VdaColors.slate300),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(String label, TextEditingController controller, FocusNode focus, String key, {bool last = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w700, color: VdaColors.slate300),
        ),
        const SizedBox(height: 4),
        InputBox(
          height: 42,
          focusNode: focus,
          child: TextField(
            key: Key(key),
            controller: controller,
            focusNode: focus,
            obscureText: true,
            obscuringCharacter: '•',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            textInputAction: last ? TextInputAction.done : TextInputAction.next,
            onSubmitted: last ? (_) => _save() : null,
            style: const TextStyle(
              fontSize: 14,
              height: 20 / 14,
              color: Colors.white,
              fontFamily: vdaMonoFont,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
            ),
            decoration: inputBoxDecoration(hint: '••••'),
          ),
        ),
      ],
    );
  }

  Widget _saveButton() {
    return Semantics(
      button: true,
      enabled: !_busy,
      child: GestureDetector(
        key: const Key('change-mpin-save'),
        onTap: _busy ? null : _save,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: _busy ? 0.5 : 1,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: VdaColors.emerald500, borderRadius: BorderRadius.circular(12)),
            child: Text(
              _busy ? t['saving']! : t['changeMpin']!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w700,
                color: VdaColors.slate950,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
