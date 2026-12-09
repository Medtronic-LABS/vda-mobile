import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:url_launcher/url_launcher.dart';

/// The government teleconsultation site the PWA opens (api.ts:37).
const esanjeevaniUrl = 'https://esanjeevani.mohfw.gov.in/#/patient/signin';

/// The red emergency card under the patient's message that caused an escalation, copied from the PWA
/// (EmergencyFallbackCard.tsx). It does not connect to or wait for a clinician.
class EmergencyCard extends StatefulWidget {
  const EmergencyCard({super.key, required this.facilities, required this.lang, required this.onBack});

  final List<ClinicalReviewFacility> facilities;
  final String lang;
  final VoidCallback onBack;

  @override
  State<EmergencyCard> createState() => _EmergencyCardState();
}

class _EmergencyCardState extends State<EmergencyCard> {
  final _hospitalsKey = GlobalKey();
  bool _showAll = false;
  String _error = '';

  String _label(String hi, String en) => widget.lang == 'hi' ? hi : en;

  Future<void> _openTeleconsultation() async {
    setState(() => _error = '');
    try {
      final opened = await launchUrl(Uri.parse(esanjeevaniUrl), mode: LaunchMode.externalApplication);
      if (!opened) throw StateError('not opened');
    } catch (_) {
      if (mounted) setState(() => _error = _label('eSanjeevani खोलने में समस्या हुई।', 'Unable to open eSanjeevani.'));
    }
  }

  void _scrollToHospitals() {
    final context = _hospitalsKey.currentContext;
    if (context != null) Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 300));
  }

  @override
  Widget build(BuildContext context) {
    final shown = _showAll ? widget.facilities : widget.facilities.take(3).toList();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: VdaColors.red950.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VdaColors.red400.withValues(alpha: 0.45)),
        boxShadow: [
          BoxShadow(
            color: VdaColors.red950.withValues(alpha: 0.4),
            blurRadius: 15,
            spreadRadius: -3,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              onTap: widget.onBack,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.arrowLeft, size: 14, color: VdaColors.red100),
                  const SizedBox(width: 4),
                  Text(
                    _label('वापस जाएं', 'Back'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: VdaColors.red100,
                      decoration: TextDecoration.underline,
                      decorationColor: VdaColors.red100,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(LucideIcons.triangleAlert, size: 20, color: VdaColors.red300),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _label('जरूरी सूचना', 'Important information'),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: VdaColors.red50),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _label(
                        'अगर आपकी हालत गंभीर है या तकलीफ बढ़ रही है, तो इंतजार न करें। तुरंत नजदीकी बड़े अस्पताल जाएं या एम्बुलेंस बुलाएं।',
                        'If your condition is serious or getting worse, do not wait. Go to a nearby large hospital or call an ambulance now.',
                      ),
                      style: const TextStyle(fontSize: 14, height: 1.625, color: VdaColors.red50),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _ActionButton(
                  icon: LucideIcons.phone,
                  label: _label('एम्बुलेंस बुलाएं', 'Call ambulance'),
                  background: VdaColors.red900.withValues(alpha: 0.55),
                  border: VdaColors.red300.withValues(alpha: 0.5),
                  foreground: Colors.white,
                  onTap: () => launchUrl(Uri(scheme: 'tel', path: '108')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionButton(
                  icon: LucideIcons.hospital,
                  iconColor: VdaColors.emerald300,
                  label: _label('नजदीकी अस्पताल', 'Nearby hospitals'),
                  background: VdaColors.slate900,
                  border: VdaColors.slate500,
                  foreground: Colors.white,
                  onTap: _scrollToHospitals,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionButton(
                  icon: LucideIcons.externalLink,
                  label: 'eSanjeevani',
                  background: Colors.white,
                  foreground: VdaColors.slate900,
                  onTap: _openTeleconsultation,
                ),
              ),
            ],
          ),
          Container(
            key: _hospitalsKey,
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: VdaColors.red300.withValues(alpha: 0.2))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _label('नजदीकी अस्पताल', 'Nearby hospitals'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: VdaColors.red100),
                ),
                const SizedBox(height: 8),
                if (widget.facilities.isEmpty)
                  Text(
                    _label(
                      'इस जगह के लिए कोई उपयुक्त अस्पताल नहीं मिला। 108 पर कॉल करें या नजदीकी बड़े अस्पताल जाएं।',
                      'No suitable hospital was found for this area. Call 108 or go to a nearby large hospital.',
                    ),
                    style: const TextStyle(fontSize: 12, height: 1.625, color: VdaColors.red100),
                  ),
                for (final facility in shown) _HospitalTile(facility: facility, label: _label),
                if (widget.facilities.length > 3)
                  GestureDetector(
                    onTap: () => setState(() => _showAll = !_showAll),
                    child: Text(
                      _showAll
                          ? _label('कम अस्पताल देखें', 'Show fewer hospitals')
                          : _label('और अस्पताल देखें', 'See more hospitals'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: VdaColors.red100,
                        decoration: TextDecoration.underline,
                        decorationColor: VdaColors.red100,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_error.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: VdaColors.red950,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: VdaColors.red300.withValues(alpha: 0.4)),
              ),
              child: Text(_error, style: const TextStyle(fontSize: 12, color: VdaColors.red50)),
            ),
        ],
      ),
    );
  }
}

/// One of the three action buttons (min height 44, as in the PWA).
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.border,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final Color? border;
  final Color? iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
          border: border == null ? null : Border.all(color: border!),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: iconColor ?? foreground),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One hospital in the emergency list (EmergencyFallbackCard.tsx:28).
class _HospitalTile extends StatelessWidget {
  const _HospitalTile({required this.facility, required this.label});

  final ClinicalReviewFacility facility;
  final String Function(String hi, String en) label;

  @override
  Widget build(BuildContext context) {
    final place = [facility.district, facility.city, facility.state].whereType<String>().where((s) => s.isNotEmpty);
    final pmjay = facility.schemes.contains('AYUSHMAN_BHARAT') || facility.schemes.contains('PMJAY');
    final details = [facility.hospitalType ?? '', pmjay ? 'PM-JAY listed' : ''].where((s) => s.isNotEmpty);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: VdaColors.slate950.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: VdaColors.slate700),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            facility.name,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white),
          ),
          const SizedBox(height: 2),
          Text(place.join(', '), style: const TextStyle(fontSize: 12, color: VdaColors.slate300)),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(details.join(' • '), style: const TextStyle(fontSize: 12, color: VdaColors.slate400)),
          ],
          const SizedBox(height: 4),
          Text(
            facility.emergencyCapabilityVerified
                ? label(
                    'आपात सुविधा की जानकारी स्रोत में दर्ज है। जाने से पहले पुष्टि कर लें।',
                    'The source lists emergency capability; please confirm before visiting.',
                  )
                : label(
                    'जाने से पहले सुविधा की उपलब्धता की पुष्टि कर लें।',
                    'Please confirm availability with the facility before visiting.',
                  ),
            style: const TextStyle(fontSize: 11, color: VdaColors.amber100),
          ),
        ],
      ),
    );
  }
}
