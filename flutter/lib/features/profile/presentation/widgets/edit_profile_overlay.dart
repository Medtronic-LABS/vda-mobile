import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/core/widgets/input_box.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/auth/domain/location_options.dart';

/// The edit-profile form over the Profile tab (ProfileTab.tsx:285-412). It covers the tab area only;
/// the bottom tabs stay visible, as in the PWA.
///
/// KNOWN ISSUE #40 (copied): the field labels, "Saving..." and the age error are English only in the PWA.
class EditProfileOverlay extends ConsumerStatefulWidget {
  const EditProfileOverlay({super.key, required this.user, required this.texts, required this.onClose});

  final UserProfile user;
  final Map<String, String> texts;
  final VoidCallback onClose;

  @override
  ConsumerState<EditProfileOverlay> createState() => _EditProfileOverlayState();
}

/// Text boxes and dropdowns are both 34 px in the PWA: `py-2` + one 16 px line (`text-xs`) + 1 px borders.
const _boxHeight = 34.0;

class _EditProfileOverlayState extends ConsumerState<EditProfileOverlay> {
  // Starting values and defaults from ProfileTab.tsx:63-68 (KNOWN ISSUE #39: default Haryana / Gurugram).
  late final _name = TextEditingController(text: widget.user.fullName);
  late final _age = TextEditingController(text: widget.user.age > 0 ? '${widget.user.age}' : '');
  late final _abha = TextEditingController(text: widget.user.abhaNumber ?? '');
  final _nameFocus = FocusNode();
  final _ageFocus = FocusNode();
  final _abhaFocus = FocusNode();
  late String _gender = widget.user.gender.isNotEmpty ? widget.user.gender : 'male';
  late String _state = widget.user.state.isNotEmpty ? widget.user.state : 'Haryana';
  late String _district = widget.user.district.isNotEmpty ? widget.user.district : 'Gurugram';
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

  /// ProfileTab.tsx:76-106.
  Future<void> _save() async {
    if (_busy) return;
    // The browser's `required` check. Expected difference: its bubble is shown in the error box instead.
    if (_name.text.isEmpty || _age.text.isEmpty) {
      setState(() => _error = 'Please fill out this field.');
      return;
    }
    final chime = ref.read(chimePlayerProvider);
    final language = ref.read(languageProvider); // the current screen language (ProfileTab.tsx:93)
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final age = int.tryParse(_age.text);
      if (age == null || age < 1 || age > 120) throw AppException('Please enter a valid age (1-120)');
      final abha = _abha.text.trim();
      await ref
          .read(authControllerProvider.notifier)
          .updateProfile(
            ProfileUpdate(
              fullName: _name.text.trim(),
              age: age,
              gender: _gender,
              state: _state,
              district: _district,
              language: language,
              // KNOWN ISSUE #43 (copied): an emptied ABHA box is left out of the save (ProfileTab.tsx:94), and the
              // backend keeps the old number when the field is missing, so a patient cannot remove their ABHA number.
              abhaNumber: abha.isEmpty ? null : abha,
            ),
          );
      chime.play('success');
      widget.onClose();
    } catch (error) {
      if (mounted) setState(() => _error = userMessageOf(error, fallback: 'Failed to update profile'));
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
                    if (error != null) ...[const SizedBox(height: 16), _ErrorBox(error)],
                    const SizedBox(height: 16),
                    ..._form(),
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
              t['editProfile']!,
              style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ),
          Semantics(
            button: true,
            child: GestureDetector(
              key: const Key('edit-profile-cancel'),
              onTap: widget.onClose,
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
    _labelled('Full Name', _textField(_name, _nameFocus, key: 'edit-name')),
    const SizedBox(height: 12),
    _pair(
      _labelled(
        'Age',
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
        'Gender',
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
        'State',
        _FormSelect(
          key: const Key('edit-state'),
          value: _state,
          options: [for (final s in statesList) (s, s)],
          onChanged: _handleStateChange,
        ),
      ),
      _labelled(
        'District',
        _FormSelect(
          key: const Key('edit-district'),
          value: _district,
          options: [for (final d in districtsFor(_state)) (d, d)],
          onChanged: (value) => setState(() => _district = value),
        ),
      ),
    ),
    const SizedBox(height: 12),
    _labelled(
      'ABHA Number (Optional)',
      _textField(_abha, _abhaFocus, key: 'edit-abha', hint: '98-XXXX-XXXX-XXXX', mono: true),
    ),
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
              _busy ? 'Saving...' : t['saveChanges']!,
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
