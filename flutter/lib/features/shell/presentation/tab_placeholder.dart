import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';

/// TEMPORARY development pages. NOT part of the parity copy.
/// Each one is replaced by the real screen from the PWA as it is built (Chat and Profile are done).
class TabPlaceholder extends StatelessWidget {
  const TabPlaceholder._({required this.icon, required this.title, required this.note});

  factory TabPlaceholder.medicines({required bool hi}) => TabPlaceholder._(
    icon: LucideIcons.pill,
    title: hi ? 'दवाइयां' : 'Medicines',
    note: 'Medicines and reminders: coming after Chat (RemindersTab.tsx)',
  );

  factory TabPlaceholder.facilities({required bool hi}) => TabPlaceholder._(
    icon: LucideIcons.building2,
    title: hi ? 'अस्पताल व योजनाएं' : 'Facilities & Schemes',
    note: 'Hospitals and schemes: coming later (PatientFacilitiesTab.tsx)',
  );

  final IconData icon;
  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32, color: VdaColors.emerald400),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white),
            ),
            const SizedBox(height: 6),
            Text(
              note,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: VdaColors.slate500),
            ),
          ],
        ),
      ),
    );
  }
}
