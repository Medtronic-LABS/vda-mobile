import 'package:sehat_saathi/features/directions/presentation/directions_texts.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/care_kind.dart';

/// What a card's "सुनें" says: the name, its kind (unless the name says it) and how far it is.
String placeSpeech({
  required String name,
  required CareKind kind,
  required bool hi,
  required String distance,
  required DirectionsTexts text,
}) {
  final kindName = kind.label(hi: hi);
  final far = distance.isEmpty
      ? null
      // "पास में" has no number: said as it is, not "पास में दूर".
      : RegExp(r'\d').hasMatch(distance)
      ? text.away(spokenDistance(distance))
      : distance;
  final parts = [name, if (!name.contains(kindName)) kindName, ?far];
  return '${parts.join(hi ? '। ' : '. ')}${hi ? '।' : '.'}';
}
