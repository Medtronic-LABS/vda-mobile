import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';

/// The green patient card at the top of the Profile tab (ProfileTab.tsx:191-226):
/// name, "+91 phone", "ABHA: …" when there is one, then three boxes: age / gender, district, language.
class ProfileSummaryCard extends StatelessWidget {
  const ProfileSummaryCard({super.key, required this.user, required this.texts});

  final UserProfile user;
  final Map<String, String> texts;

  @override
  Widget build(BuildContext context) {
    final abha = user.abhaNumber;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: VdaColors.emerald500.withValues(alpha: 0.4), width: 2),
        // bg-gradient-to-tr from-slate-900 via-emerald-950/80 to-teal-900
        gradient: LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [VdaColors.slate900, VdaColors.emerald950.withValues(alpha: 0.8), VdaColors.teal900],
        ),
        // shadow-xl shadow-emerald-950/50
        boxShadow: [
          BoxShadow(
            color: VdaColors.emerald950.withValues(alpha: 0.5),
            offset: const Offset(0, 20),
            blurRadius: 25,
            spreadRadius: -5,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            user.fullName,
            style: const TextStyle(fontSize: 18, height: 28 / 18, fontWeight: FontWeight.w900, color: Colors.white),
          ),
          const SizedBox(height: 6),
          Text(
            '+91 ${user.phone}',
            style: const TextStyle(
              fontFamily: vdaMonoFont,
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w700,
              color: VdaColors.emerald300,
            ),
          ),
          if (abha != null && abha.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'ABHA: $abha',
              style: const TextStyle(fontFamily: vdaMonoFont, fontSize: 12, height: 16 / 12, color: VdaColors.slate300),
            ),
          ],
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: VdaColors.emerald500.withValues(alpha: 0.3))),
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _InfoBox(label: texts['ageGender']!, value: '${user.age} / ${_genderLetter()}'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _InfoBox(label: texts['location']!, value: user.district, valueColor: VdaColors.emerald300),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _InfoBox(
                      label: texts['language']!,
                      value: toUiLang(user.language) == 'en' ? 'English' : 'हिन्दी',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _genderLetter() => switch (user.gender) {
    'male' => 'M',
    'female' => 'F',
    _ => 'O',
  };
}

class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.label, required this.value, this.valueColor = Colors.white});

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10, height: 16 / 10, color: VdaColors.slate400),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis, // `truncate` on the district
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w700, color: valueColor),
          ),
        ],
      ),
    );
  }
}
