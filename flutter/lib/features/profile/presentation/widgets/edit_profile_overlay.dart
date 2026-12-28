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
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/auth/domain/auth_rules.dart';
import 'package:sehat_saathi/features/auth/domain/location_options.dart';
import 'package:sehat_saathi/features/auth/presentation/auth_texts.dart';

/// The edit-profile form (ProfileTab.tsx:285-412), saved with `POST /rx/patient/profile`.
///
/// Over the Profile tab it covers the tab area only; the bottom tabs stay visible, as in the PWA. Without
/// [onClose] it is the one-time "complete your details" form for an account made before profiles: no Cancel,
/// with [intro] above and [footer] (sign out) below.
class EditProfileOverlay extends ConsumerStatefulWidget {
  const EditProfileOverlay({
    super.key,
    required this.user,
    required this.texts,
    required this.onClose,
    this.title,
    this.intro,
    this.saveLabel,
    this.footer,
  });

  final UserProfile user;
  final Map<String, String> texts;
  final VoidCallback? onClose;

  /// Defaults to "प्रोफ़ाइल बदलें / Edit Profile".
  final String? title;
  final String? intro;

  /// Defaults to "परिवर्तन सहेजें / Save Changes".
  final String? saveLabel;
  final Widget? footer;

  @override
  ConsumerState<EditProfileOverlay> createState() => _EditProfileOverlayState();
}

/// Text boxes and dropdowns are both 34 px in the PWA: `py-2` + one 16 px line (`text-xs`) + 1 px borders.
const _boxHeight = 34.0;

class _EditProfileOverlayState extends ConsumerState<EditProfileOverlay> {
  // Starting values from the profile; Haryana / Faridabad when it has none (the pilot; was Gurugram, #39).
  late final _name = TextEditingController(text: widget.user.fullName);
  late final _age = TextEditingController(text: widget.user.age > 0 ? '${widget.user.age}' : '');
  late final _abha = TextEditingController(text: widget.user.abhaNumber ?? '');
  final _nameFocus = FocusNode();
  final _ageFocus = FocusNode();
  final _abhaFocus = FocusNode();
  late String _gender = widget.user.gender.isNotEmpty ? widget.user.gender : 'male';
  late String _state = widget.user.state.isNotEmpty ? widget.user.state : 'Haryana';
  late String _district = widget.user.district.isNotEmpty ? widget.user.district : 'Faridabad';
  bool _busy = false;
  String? _error;

  Map<String, String> get t => widget.texts;

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    _abha.dispose();
    _nameFocus.dispose();
    _ageFocus.dispose();
    _abhaFocus.dispose();
    super.dispose();
  }

  /// A new state selects its first district (ProfileTab.tsx:70-74).
  void _handleStateChange(String state) => setState(() {
    _state = state;
    _district = districtsFor(state).first;
  });

  /// ProfileTab.tsx:76-106, with the server's own checks first.
  Future<void> _save() async {
    if (_busy) return;
    final chime = ref.read(chimePlayerProvider);
    final hi = ref.read(languageProvider) == 'hi';
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (name.length < 2) throw const AuthException(AuthFailure.name);
      final age = int.tryParse(_age.text);
      if (age == null || age < 1 || age > 120) throw const AuthException(AuthFailure.age);
      final abha = cleanAbha(_abha.text);
      if (abha == null) throw const AuthException(AuthFailure.abha);
      await ref
          .read(authControllerProvider.notifier)
          .updateProfile(
            ProfileUpdate(
              fullName: name,
              age: age,
              gender: _gender,
              state: _state,
              district: _district,
              // The current screen language (ProfileTab.tsx:93): the chat answers in it.
              language: ref.read(languageProvider),
              // An emptied box removes the number (it was kept before, KNOWN ISSUE #43).
              abhaNumber: abha.isEmpty ? null : abha,
              setAbha: true,
            ),
          );
      chime.play('success');
      widget.onClose?.call();
    } catch (error) {
      if (mounted) setState(() => _error = authErrorText(error, hi: hi));
      chime.play('error'); // KNOWN ISSUE #4 (copied): plays the success tone.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12), // backdrop-blur-md
        child: ColoredBox(
          color: VdaColors.slate950.withValues(alpha: 0.95),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 448), // max-w-md
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(),
                    if (widget.intro case final intro?) ...[
                      const SizedBox(height: 12),
                      Text(intro, style: const TextStyle(fontSize: 13, height: 1.5, color: VdaColors.slate300)),
                    ],
                    if (error != null) ...[const SizedBox(height: 16), _ErrorBox(error)],
                    const SizedBox(height: 16),
                    ..._form(),
                    if (widget.footer case final footer?) ...[const SizedBox(height: 16), footer],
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
          const Icon(LucideIcons.edit3, size: 16, color: VdaColors.emerald400),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              widget.title ?? t['editProfile']!,
              style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ),
          if (widget.onClose case final onClose?)
            Semantics(
              button: true,
              child: GestureDetector(
                key: const Key('edit-profile-cancel'),
                onTap: onClose,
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

  List<Widget> _form() => [
    _labelled(t['fullName']!, _textField(_name, _nameFocus, key: 'edit-name')),
    const SizedBox(height: 12),
    _pair(
      _labelled(
        t['age']!,
        _textField(
          _age,
          _ageFocus,
          key: 'edit-age',
          keyboardType: TextInputType.number,
          // Expected difference: only digits can be typed (max 3); the same check runs on save.
          formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
        ),
      ),
      _labelled(
        t['gender']!,
        _FormSelect(
          key: const Key('edit-gender'),
          value: _gender,
          options: [('male', t['genderMale']!), ('female', t['genderFemale']!), ('other', t['genderOther']!)],
          onChanged: (value) => setState(() => _gender = value),
        ),
      ),
    ),
    const SizedBox(height: 12),
    _pair(
      _labelled(
        t['state']!,
        _FormSelect(
          key: const Key('edit-state'),
          value: _state,
          options: [for (final s in statesList) (s, s)],
          onChanged: _handleStateChange,
        ),
      ),
      _labelled(
        t['district']!,
        _FormSelect(
          key: const Key('edit-district'),
          value: _district,
          options: [for (final d in districtsFor(_state)) (d, d)],
          onChanged: (value) => setState(() => _district = value),
        ),
      ),
    ),
    const SizedBox(height: 12),
    _labelled(t['abha']!, _textField(_abha, _abhaFocus, key: 'edit-abha', hint: '98-XXXX-XXXX-XXXX', mono: true)),
    const SizedBox(height: 20), // space-y-3 + pt-2
    _saveButton(),
  ];

  Widget _pair(Widget left, Widget right) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: left),
      const SizedBox(width: 8),
      Expanded(child: right),
    ],
  );

  Widget _labelled(String label, Widget field) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w700, color: VdaColors.slate300),
      ),
      const SizedBox(height: 4),
      field,
    ],
  );

  Widget _textField(
    TextEditingController controller,
    FocusNode focusNode, {
    required String key,
    String? hint,
    bool mono = false,
    TextInputType? keyboardType,
    List<TextInputFormatter>? formatters,
  }) {
    final field = TextField(
      key: Key(key),
      controller: controller,
      focusNode: focusNode,
      keyboardType: keyboardType,
      inputFormatters: formatters,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _save(), // Enter submits the form, as in the browser
      style: TextStyle(fontFamily: mono ? vdaMonoFont : null, fontSize: 12, height: 16 / 12, color: Colors.white),
      decoration: inputBoxDecoration(hint: hint),
    );
    return InputBox(height: _boxHeight, focusNode: focusNode, child: field);
  }

  Widget _saveButton() {
    return Semantics(
      button: true,
      enabled: !_busy,
      child: GestureDetector(
        key: const Key('edit-profile-save'),
        onTap: _busy ? null : _save,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: _busy ? 0.5 : 1,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: VdaColors.emerald500, borderRadius: BorderRadius.circular(12)),
            child: Text(
              _busy ? t['saving']! : (widget.saveLabel ?? t['saveChanges']!),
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

/// A dropdown in the edit form's style. Expected difference: a Flutter menu instead of the browser's `<select>`.
class _FormSelect extends StatelessWidget {
  const _FormSelect({super.key, required this.value, required this.options, required this.onChanged});

  final String value;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    // A saved value missing from the list shows the first option, as a browser `<select>` does.
    final shown = options.any((option) => option.$1 == value) ? value : options.first.$1;
    return InputBox(
      height: _boxHeight,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: shown,
          isDense: true,
          isExpanded: true,
          iconSize: 16, // the browser's small select arrow
          dropdownColor: VdaColors.slate900,
          iconEnabledColor: VdaColors.slate400,
          style: const TextStyle(fontSize: 12, height: 16 / 12, color: Colors.white),
          items: [for (final (key, label) in options) DropdownMenuItem(value: key, child: Text(label))],
          onChanged: (selected) {
            if (selected != null) onChanged(selected);
          },
        ),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: VdaColors.red950.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: VdaColors.red500.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(LucideIcons.alertCircle, size: 16, color: VdaColors.red300),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontSize: 12, height: 16 / 12, color: VdaColors.red300),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
