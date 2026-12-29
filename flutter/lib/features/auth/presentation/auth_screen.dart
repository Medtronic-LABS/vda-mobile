import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/widgets/input_box.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/auth/domain/auth_rules.dart';
import 'package:sehat_saathi/features/auth/domain/location_options.dart';
import 'package:sehat_saathi/features/auth/presentation/auth_texts.dart';

/// Sign in / sign up screen, with the PWA's layout (vda-mobile/src/components/AuthScreen.tsx).
///
/// Mobile number + MPIN (4 or 6 digits) is the app's only sign-in (the backend's patient sign-in). The same checks
/// as the server run before sending, and each refusal shows the app's own message in the screen language.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, required this.onAuthenticated, this.currentLang = 'hi', this.onLangChange});

  final void Function(UserProfile user) onAuthenticated;
  final String currentLang;
  final void Function(String lang)? onLangChange;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

/// Texts from AuthScreen.tsx:139-192.
const _texts = <String, Map<String, String>>{
  'hi': {
    'appName': 'सेहत साथी',
    'signInTab': 'साइन इन',
    'signUpTab': 'नया खाता बनाएं',
    'welcomeBack': 'पुनः स्वागत है',
    'createAccount': 'प्रोफ़ाइल बनाएं',
    'phoneLabel': 'मोबाइल नंबर',
    'phonePlaceholder': '98XXXXXXXX',
    'pinLabel': 'MPIN (4 या 6 अंक)',
    'newPinLabel': 'नया MPIN बनाएं (4 या 6 अंक)',
    'pinPlaceholder': '••••',
    'nameLabel': 'पूरा नाम',
    'namePlaceholder': 'उदा. रमेश कुमार',
    'ageLabel': 'उम्र',
    'agePlaceholder': 'उदा. 45',
    'genderLabel': 'लिंग',
    'genderMale': 'पुरुष',
    'genderFemale': 'महिला',
    'genderOther': 'अन्य',
    'stateLabel': 'राज्य',
    'districtLabel': 'ज़िला',
    'abhaLabel': 'ABHA स्वास्थ्य खाता (वैकल्पिक)',
    'abhaPlaceholder': '98-XXXX-XXXX-XXXX',
    'signInBtn': 'लॉग इन करें',
    'signUpBtn': 'खाता बनाएं व आगे बढ़ें',
    'privacyText': 'आपकी प्रोफ़ाइल, पर्ची की फ़ोटो, रिमाइंडर समय और दवा के जवाब VDA सेवा पर सुरक्षित रखे जाते हैं, ताकि आपकी नर्स और डॉक्टर आपकी मदद कर सकें। अपना MPIN किसी को न बताएं।',
  },
  'en': {
    'appName': 'Sehat Saathi',
    'signInTab': 'Sign In',
    'signUpTab': 'Sign Up',
    'welcomeBack': 'Welcome Back',
    'createAccount': 'Create Profile',
    'phoneLabel': 'Mobile Number',
    'phonePlaceholder': '98XXXXXXXX',
    'pinLabel': 'MPIN (4 or 6 digits)',
    'newPinLabel': 'Create an MPIN (4 or 6 digits)',
    'pinPlaceholder': '••••',
    'nameLabel': 'Full Name',
    'namePlaceholder': 'e.g. Ramesh Kumar',
    'ageLabel': 'Age',
    'agePlaceholder': 'e.g. 45',
    'genderLabel': 'Gender',
    'genderMale': 'Male',
    'genderFemale': 'Female',
    'genderOther': 'Other',
    'stateLabel': 'State',
    'districtLabel': 'District',
    'abhaLabel': 'ABHA Health Number (Optional)',
    'abhaPlaceholder': '98-XXXX-XXXX-XXXX',
    'signInBtn': 'Sign In',
    'signUpBtn': 'Create Account & Continue',
    'privacyText': 'Your profile, prescription photos, reminder times and medicine answers are kept securely by the VDA service, so your nurse and doctor can help you. Never share your MPIN.',
  },
};

class _AuthScreenState extends ConsumerState<AuthScreen> with SingleTickerProviderStateMixin {
  String _mode = 'signin';
  late String _lang = toUiLang(widget.currentLang);
  bool _showPin = false;
  bool _loading = false;
  bool _pressed = false;
  String? _errorMessage;

  final _phone = TextEditingController();
  final _pin = TextEditingController();
  final _fullName = TextEditingController();
  final _age = TextEditingController();
  final _abha = TextEditingController();
  // The pilot is in Ballabgarh, Faridabad: Haryana / Faridabad first (was Gurugram, KNOWN ISSUE #39).
  String _gender = 'male';
  String _state = 'Haryana';
  String _district = 'Faridabad';

  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 1));

  // One per text box, so a tap anywhere in the box moves the cursor into it (see InputBox).
  final _fullNameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _pinFocus = FocusNode();
  final _ageFocus = FocusNode();
  final _abhaFocus = FocusNode();

  Map<String, String> get t => _texts[toUiLang(_lang)]!;

  @override
  void dispose() {
    for (final controller in [_phone, _pin, _fullName, _age, _abha]) {
      controller.dispose();
    }
    for (final focusNode in [_fullNameFocus, _phoneFocus, _pinFocus, _ageFocus, _abhaFocus]) {
      focusNode.dispose();
    }
    _spin.dispose();
    super.dispose();
  }

  void _handleLangSelect(String selected) {
    setState(() => _lang = selected);
    widget.onLangChange?.call(selected);
    ref.read(chimePlayerProvider).play('start');
  }

  void _handleStateChange(String newState) {
    setState(() {
      _state = newState;
      _district = districtsFor(newState).first;
    });
  }

  void _setMode(String mode) => setState(() {
    _mode = mode;
    _errorMessage = null;
  });

  Future<void> _handleSubmit() async {
    if (_loading) return;
    final chime = ref.read(chimePlayerProvider);
    final service = ref.read(authServiceProvider);
    final hi = _lang == 'hi';
    final signUp = _mode == 'signup';
    setState(() {
      _errorMessage = null;
      _loading = true;
    });
    _spin.repeat();
    try {
      final phone = cleanPhone(_phone.text);
      final mpin = _pin.text;
      if (!signUp) {
        if (phone == null) throw const AuthException(AuthFailure.phone);
        // Only the length here: the MPIN the patient has (or the ANM gave) is checked by the server.
        if (mpinProblem(mpin) == AuthFailure.mpinLength) throw const AuthException(AuthFailure.mpinLength);
        final user = await service.login(phone, mpin);
        chime.play('success');
        widget.onAuthenticated(user);
      } else {
        final name = _fullName.text.trim().replaceAll(RegExp(r'\s+'), ' ');
        if (name.length < 2) throw const AuthException(AuthFailure.name);
        if (phone == null) throw const AuthException(AuthFailure.phone);
        final problem = mpinProblem(mpin);
        if (problem != null) throw AuthException(problem);
        final age = int.tryParse(_age.text);
        if (age == null || age < 1 || age > 120) throw const AuthException(AuthFailure.age);
        final abha = cleanAbha(_abha.text);
        if (abha == null) throw const AuthException(AuthFailure.abha);
        final user = await service.signup(
          SignupRequest(
            phone: phone,
            mpin: mpin,
            fullName: name,
            age: age,
            gender: _gender,
            state: _state,
            district: _district,
            language: _lang,
            abhaNumber: abha.isEmpty ? null : abha,
          ),
        );
        chime.play('success');
        widget.onAuthenticated(user);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = authErrorText(error, hi: hi, signUp: signUp);
        // The number already has an account: the sign-in form, with the number kept.
        if (error is AuthException && error.failure == AuthFailure.alreadyRegistered) {
          _mode = 'signin';
          _pin.clear();
        }
      });
      chime.play('error'); // KNOWN ISSUE #4 (copied): 'error' plays the success tone.
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _spin.stop();
      }
    }
  }

  // ---------------------------------------------------------------- layout

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: VdaColors.slate950,
      body: Column(
        children: [
          _header(topInset),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 448), // max-w-md
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24), child: _body()),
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

  Widget _header(double topInset) {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12 + topInset, 16, 12),
      decoration: BoxDecoration(
        color: VdaColors.slate900.withValues(alpha: 0.9),
        border: const Border(bottom: BorderSide(color: VdaColors.slate800)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: const LinearGradient(
                    begin: Alignment.bottomLeft,
                    end: Alignment.topRight,
                    colors: [VdaColors.emerald600, VdaColors.teal500],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: VdaColors.emerald950.withValues(alpha: 0.5),
                      blurRadius: 6,
                      spreadRadius: -1,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(LucideIcons.sparkles, size: 16, color: Colors.white),
              ),
              const SizedBox(width: 8),
              Text(
                t['appName']!,
                style: const TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: -0.35,
                ),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: VdaColors.slate950,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: VdaColors.slate800),
            ),
            child: Row(
              children: [_langPill('hi', 'हि', 'हिन्दी'), const SizedBox(width: 4), _langPill('en', 'EN', 'English')],
            ),
          ),
        ],
      ),
    );
  }

  Widget _langPill(String code, String label, String name) {
    final selected = _lang == code;
    return Semantics(
      label: name,
      button: true,
      selected: selected,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => _handleLangSelect(code),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? VdaColors.emerald500 : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w700,
              color: selected ? VdaColors.slate950 : VdaColors.slate400,
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    final signup = _mode == 'signup';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _modeToggle(),
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Text(
            signup ? t['createAccount']! : t['welcomeBack']!,
            style: const TextStyle(
              fontSize: 20,
              height: 28 / 20,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
        ),
        if (_errorMessage != null) _errorBox(_errorMessage!),
        if (signup) ...[_nameField(), _gap],
        _phoneField(),
        _gap,
        _pinField(),
        if (signup) ...[
          _gap,
          _twoColumns(_ageField(), _genderField()),
          _gap,
          _twoColumns(_stateField(), _districtField()),
          _gap,
          _abhaField(),
        ],
        _gap,
        _submitButton(),
        if (!signup)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              forgotMpinText(hi: _lang == 'hi'),
              key: const Key('forgot-mpin'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, height: 1.5, color: VdaColors.slate400),
            ),
          ),
        if (signup)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              t['privacyText']!,
              style: const TextStyle(fontSize: 11, height: 1.625, color: VdaColors.slate400),
            ),
          ),
      ],
    );
  }

  static const _gap = SizedBox(height: 16); // space-y-4

  Widget _modeToggle() {
    Widget segment(String mode, String label) {
      final selected = _mode == mode;
      return Expanded(
        child: GestureDetector(
          onTap: () => _setMode(mode),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? VdaColors.emerald500 : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              boxShadow: selected
                  ? const [BoxShadow(color: Color(0x1A000000), blurRadius: 6, spreadRadius: -1, offset: Offset(0, 4))]
                  : null,
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w700,
                color: selected ? VdaColors.slate950 : VdaColors.slate400,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: VdaColors.slate900,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VdaColors.slate800),
      ),
      child: Row(children: [segment('signin', t['signInTab']!), segment('signup', t['signUpTab']!)]),
    );
  }

  Widget _errorBox(String message) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: VdaColors.red950.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VdaColors.red500.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(LucideIcons.circleAlert, size: 16, color: VdaColors.red400),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: const TextStyle(fontSize: 12, height: 1.375, color: VdaColors.red300)),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- fields

  Widget _label(String text, {IconData? icon}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: VdaColors.emerald400), const SizedBox(width: 6)],
          Flexible(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w700,
                color: VdaColors.slate300,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Box heights from the PWA's classes (AuthScreen.tsx:290-432): `py-2.5` + 1 px borders around one line of
  /// `text-sm` (20 px) for name, phone, PIN and age, or `text-xs` (16 px) for the dropdowns and ABHA.
  static const _textBoxHeight = 42.0;
  static const _smallBoxHeight = 38.0;
  static const _boxPadding = EdgeInsets.symmetric(horizontal: 14); // px-3.5

  static const _inputText = TextStyle(fontSize: 14, height: 20 / 14, color: Colors.white);

  Widget _nameField() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _label(t['nameLabel']!, icon: LucideIcons.user),
      InputBox(
        height: _textBoxHeight,
        padding: _boxPadding,
        focusNode: _fullNameFocus,
        child: TextField(
          key: const Key('name'),
          controller: _fullName,
          focusNode: _fullNameFocus,
          style: _inputText,
          textInputAction: TextInputAction.next,
          decoration: inputBoxDecoration(hint: t['namePlaceholder']),
        ),
      ),
    ],
  );

  Widget _phoneField() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _label(t['phoneLabel']!, icon: LucideIcons.phone),
      Stack(
        alignment: Alignment.centerLeft,
        children: [
          InputBox(
            height: _textBoxHeight,
            padding: const EdgeInsets.fromLTRB(48, 0, 14, 0), // pl-12 leaves room for "+91"
            focusNode: _phoneFocus,
            child: TextField(
              key: const Key('phone'),
              controller: _phone,
              focusNode: _phoneFocus,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
              style: _inputText.copyWith(fontFamily: vdaMonoFont, fontWeight: FontWeight.w700, letterSpacing: 0.7),
              decoration: inputBoxDecoration(hint: t['phonePlaceholder']),
            ),
          ),
          const Positioned(
            left: 14,
            child: IgnorePointer(
              child: Text(
                '+91',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: VdaColors.slate400,
                  fontFamily: vdaMonoFont,
                ),
              ),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _pinField() {
    final hi = _lang == 'hi';
    final toggleLabel = hi ? (_showPin ? 'पिन छिपाएँ' : 'पिन दिखाएँ') : (_showPin ? 'Hide PIN' : 'Show PIN');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label(_mode == 'signup' ? t['newPinLabel']! : t['pinLabel']!, icon: LucideIcons.lock),
        Stack(
          alignment: Alignment.centerRight,
          children: [
            InputBox(
              height: _textBoxHeight,
              padding: const EdgeInsets.fromLTRB(14, 0, 40, 0), // pr-10 leaves room for the eye button
              focusNode: _pinFocus,
              child: TextField(
                key: const Key('pin'),
                controller: _pin,
                focusNode: _pinFocus,
                obscureText: !_showPin,
                obscuringCharacter: '•',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                textInputAction: _mode == 'signin' ? TextInputAction.done : TextInputAction.next,
                onSubmitted: _mode == 'signin' ? (_) => _handleSubmit() : null,
                style: _inputText.copyWith(fontFamily: vdaMonoFont, fontWeight: FontWeight.w700, letterSpacing: 1.4),
                decoration: inputBoxDecoration(hint: t['pinPlaceholder']),
              ),
            ),
            Positioned(
              right: 12,
              child: Semantics(
                label: toggleLabel,
                button: true,
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: () => setState(() => _showPin = !_showPin),
                  child: Icon(_showPin ? LucideIcons.eyeOff : LucideIcons.eye, size: 16, color: VdaColors.slate400),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _twoColumns(Widget left, Widget right) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: left),
      const SizedBox(width: 12),
      Expanded(child: right),
    ],
  );

  Widget _ageField() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _label(t['ageLabel']!, icon: LucideIcons.calendar),
      InputBox(
        height: _textBoxHeight,
        padding: _boxPadding,
        focusNode: _ageFocus,
        child: TextField(
          key: const Key('age'),
          controller: _age,
          focusNode: _ageFocus,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
          style: _inputText,
          decoration: inputBoxDecoration(hint: t['agePlaceholder']),
        ),
      ),
    ],
  );

  /// HTML <select> look: small bold white text in the same box (AuthScreen.tsx:373-381).
  Widget _select({
    required String value,
    required List<(String, String)> options,
    required ValueChanged<String> onChanged,
  }) {
    return InputBox(
      height: _smallBoxHeight,
      padding: _boxPadding,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          isExpanded: true,
          dropdownColor: VdaColors.slate900,
          iconEnabledColor: VdaColors.slate400,
          style: const TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w700, color: Colors.white),
          items: [for (final (key, label) in options) DropdownMenuItem(value: key, child: Text(label))],
          onChanged: (selected) {
            if (selected != null) onChanged(selected);
          },
        ),
      ),
    );
  }

  Widget _genderField() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _label(t['genderLabel']!),
      _select(
        value: _gender,
        options: [('male', t['genderMale']!), ('female', t['genderFemale']!), ('other', t['genderOther']!)],
        onChanged: (value) => setState(() => _gender = value),
      ),
    ],
  );

  Widget _stateField() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _label(t['stateLabel']!, icon: LucideIcons.mapPin),
      _select(value: _state, options: [for (final s in statesList) (s, s)], onChanged: _handleStateChange),
    ],
  );

  Widget _districtField() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _label(t['districtLabel']!),
      _select(
        value: _district,
        options: [for (final d in districtsFor(_state)) (d, d)],
        onChanged: (value) => setState(() => _district = value),
      ),
    ],
  );

  Widget _abhaField() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _label(t['abhaLabel']!, icon: LucideIcons.fileText),
      InputBox(
        height: _smallBoxHeight,
        padding: _boxPadding,
        focusNode: _abhaFocus,
        child: TextField(
          key: const Key('abha'),
          controller: _abha,
          focusNode: _abhaFocus,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _handleSubmit(),
          style: const TextStyle(
            fontSize: 12,
            height: 16 / 12,
            color: Colors.white,
            fontFamily: vdaMonoFont,
            fontWeight: FontWeight.w700,
          ),
          decoration: inputBoxDecoration(hint: t['abhaPlaceholder']),
        ),
      ),
    ],
  );

  Widget _submitButton() {
    final label = _mode == 'signin' ? t['signInBtn']! : t['signUpBtn']!;
    return Semantics(
      button: true,
      enabled: !_loading,
      child: GestureDetector(
        onTapDown: _loading ? null : (_) => setState(() => _pressed = true),
        onTapUp: _loading ? null : (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: _loading ? null : _handleSubmit,
        child: AnimatedScale(
          scale: _pressed ? 0.98 : 1, // active:scale-[0.98]
          duration: const Duration(milliseconds: 100),
          child: Opacity(
            opacity: _loading ? 0.5 : 1,
            child: Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: VdaColors.emerald500,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: VdaColors.emerald950.withValues(alpha: 0.6),
                    blurRadius: 15,
                    spreadRadius: -3,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: _loading
                    ? [
                        RotationTransition(
                          turns: _spin,
                          child: const Text(
                            '⟳',
                            style: TextStyle(fontSize: 16, height: 1.5, color: VdaColors.slate950),
                          ),
                        ),
                      ]
                    : [
                        Text(
                          label,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 20 / 14,
                            fontWeight: FontWeight.w700,
                            color: VdaColors.slate950,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(LucideIcons.arrowRight, size: 16, color: VdaColors.slate950),
                      ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
