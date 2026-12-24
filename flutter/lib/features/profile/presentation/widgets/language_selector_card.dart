import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';

/// The language card on the Profile tab (ProfileTab.tsx:229-260): हिन्दी (Hindi) and English,
/// with a check mark on the current one.
class LanguageSelectorCard extends StatelessWidget {
  const LanguageSelectorCard({super.key, required this.title, required this.selected, required this.onSelect});

  final String title;

  /// The current screen language.
  final String selected;
  final ValueChanged<String> onSelect;

  static const _options = [('hi', 'हिन्दी (Hindi)'), ('en', 'English')];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VdaColors.slate900,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VdaColors.slate800),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.globe, size: 16, color: VdaColors.emerald400),
              const SizedBox(width: 6),
              Text(
                title,
                style: const TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w700, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _option(_options[0])),
              const SizedBox(width: 8),
              Expanded(child: _option(_options[1])),
            ],
          ),
        ],
      ),
    );
  }

  Widget _option((String, String) option) {
    final (code, label) = option;
    final active = selected == code;
    return Semantics(
      button: true,
      selected: active,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        key: Key('profile-lang-$code'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelect(code),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: active ? VdaColors.emerald500 : VdaColors.slate950,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: active ? VdaColors.emerald400 : VdaColors.slate800),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w700,
                    color: active ? VdaColors.slate950 : VdaColors.slate300,
                  ),
                ),
              ),
              if (active) const Icon(LucideIcons.check, size: 14, color: VdaColors.slate950),
            ],
          ),
        ),
      ),
    );
  }
}
