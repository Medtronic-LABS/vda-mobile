/// The Hospitals & Schemes tab's texts (PatientFacilitiesTab.tsx:38-54).
///
/// The title here is "योजनाएँ" with ँ, as in the PWA; the tab bar label is "योजनाएं" with ं (utils/i18n.ts).
class FacilitiesTexts {
  const FacilitiesTexts._({
    required this.title,
    required this.hospitals,
    required this.schemes,
    required this.search,
    required this.pmjay,
    required this.call,
    required this.emptyFacilities,
    required this.emptySchemes,
    required this.eligibility,
    required this.documents,
    required this.application,
    required this.official,
    required this.retry,
    required this.loading,
    required this.nearYou,
    required this.about,
    required this.km,
    required this.straightLine,
    required this.approximate,
  });

  final String title;
  final String hospitals;
  final String schemes;
  final String search;
  final String pmjay;
  final String call;
  final String emptyFacilities;
  final String emptySchemes;

  /// Used twice, as in the PWA: the amber notice above the schemes, and the bold start of each scheme's
  /// eligibility line.
  final String eligibility;
  final String documents;
  final String application;
  final String official;
  final String retry;
  final String loading;

  /// Not in the PWA: the list is sorted from the phone's position, and each hospital says how far it is.
  final String nearYou;
  final String about;
  final String km;
  final String straightLine;
  final String approximate;

  /// "लगभग 2.3 किमी": straight from the phone, in a hospital row (the "about" says it is not by road).
  String aboutKm(double kilometres) {
    final number = kilometres == kilometres.roundToDouble()
        ? kilometres.toStringAsFixed(0)
        : kilometres.toStringAsFixed(1);
    return '$about $number $km';
  }

  /// Under a hospital on the PM-JAY list: the Ayushman card works there.
  String get ayushman => identical(this, hindi) ? 'आयुष्मान कार्ड से इलाज' : 'Ayushman card accepted';

  /// "लगभग 2.3 किमी (सीधी दूरी)": from the phone, as the crow flies, not by road. [approximateLocation] adds that
  /// only the hospital's village or sector is known.
  String distance(double kilometres, {required bool approximateLocation}) {
    final number = kilometres == kilometres.roundToDouble()
        ? kilometres.toStringAsFixed(0)
        : kilometres.toStringAsFixed(1);
    return '$about $number $km ($straightLine${approximateLocation ? ', $approximate' : ''})';
  }

  static const hindi = FacilitiesTexts._(
    title: 'अस्पताल व योजनाएँ',
    hospitals: 'अस्पताल',
    schemes: 'सरकारी योजनाएँ',
    search: 'नाम से खोजें',
    pmjay: 'PM-JAY सूचीबद्ध',
    call: 'कॉल करें',
    emptyFacilities: 'आपके दर्ज क्षेत्र के लिए अभी कोई स्रोत-समर्थित सुविधा नहीं मिली।',
    emptySchemes: 'आपके राज्य के लिए अभी कोई स्रोत-समर्थित योजना उपलब्ध नहीं है।',
    eligibility: 'पात्रता के लिए आधिकारिक सत्यापन जरूरी है।',
    documents: 'जरूरी दस्तावेज',
    application: 'आवेदन की जानकारी',
    official: 'आधिकारिक जानकारी',
    retry: 'फिर कोशिश करें',
    loading: 'स्रोत-समर्थित जानकारी लोड हो रही है…',
    nearYou: 'आपकी लोकेशन से सबसे पास पहले',
    about: 'लगभग',
    km: 'किमी',
    straightLine: 'सीधी दूरी',
    approximate: 'जगह अंदाज़न',
  );

  static const english = FacilitiesTexts._(
    title: 'Hospitals & Schemes',
    hospitals: 'Hospitals',
    schemes: 'Government schemes',
    search: 'Search by name',
    pmjay: 'PM-JAY listed',
    call: 'Call',
    emptyFacilities: 'No source-backed facility was found for your registered area.',
    emptySchemes: 'No source-backed scheme is currently available for your state.',
    eligibility: 'Eligibility requires official verification.',
    documents: 'Required documents',
    application: 'How to apply',
    official: 'Official information',
    retry: 'Try again',
    loading: 'Loading source-backed information…',
    nearYou: 'Nearest to your location first',
    about: 'About',
    km: 'km',
    straightLine: 'straight line',
    approximate: 'location approximate',
  );
}
