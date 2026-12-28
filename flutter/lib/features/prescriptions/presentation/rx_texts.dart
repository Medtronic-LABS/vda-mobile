import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';

/// The prescription photo screens' texts, Hindi and English saying the same thing.
///
/// DRAFT: wording from Akash's upload page (`rx/static/upload.html`), the prescription workflow deck and the
/// handover brief; it needs Dr. Garima's sign-off. Kept in this one file so wording changes need no other change.
class RxTexts {
  const RxTexts._({
    required this.hi,
    required this.title,
    required this.back,
    required this.emergency,
    required this.lockedTitle,
    required this.lockedBody,
    required this.lockedBodyWithChat,
    required this.medicinesLockedTitle,
    required this.medicinesLockedBody,
    required this.goToPrescription,
    required this.takePhoto,
    required this.takeClearerPhoto,
    required this.takeAgain,
    required this.send,
    required this.opening,
    required this.sending,
    required this.tipWhole,
    required this.tipFlat,
    required this.previewQuestion,
    required this.sent,
    required this.retake,
    required this.checkAgain,
    required this.checking,
    required this.statusFailed,
    required this.yourPhotos,
    required this.photoAlt,
    required this.anmNote,
    required this.seeStatus,
    required this.ok,
  });

  final bool hi;
  final String title;
  final String back;
  final String emergency;

  /// The lock message above the photo while no prescription is approved.
  final String lockedTitle;
  final String lockedBody;
  final String lockedBodyWithChat;

  /// The Medicines tab while locked.
  final String medicinesLockedTitle;
  final String medicinesLockedBody;
  final String goToPrescription;

  final String takePhoto;
  final String takeClearerPhoto;
  final String takeAgain;
  final String send;
  final String opening;
  final String sending;
  final String tipWhole;
  final String tipFlat;
  final String previewQuestion;
  final String sent;
  final String retake;
  final String checkAgain;
  final String checking;
  final String statusFailed;
  final String yourPhotos;
  final String photoAlt;

  /// Heads the ANM's own note on a photo she could not use.
  final String anmNote;

  /// The decision banner's buttons.
  final String seeStatus;
  final String ok;

  /// A photo problem the server found (`_quality` in `rx/pipeline.py`).
  String problem(RxPhotoProblem problem) => switch (problem) {
    RxPhotoProblem.blurred =>
      hi ? 'फ़ोटो धुंधली है। फ़ोन स्थिर रखकर फिर से लें।' : 'The photo is blurry. Hold the phone still and try again.',
    RxPhotoProblem.tooDark =>
      hi ? 'फ़ोटो बहुत अंधेरी है। अच्छी रोशनी में लें।' : 'The photo is too dark. Take it in good light.',
    RxPhotoProblem.tooBright =>
      hi
          ? 'फ़ोटो बहुत चमकीली है। पर्चे पर सीधी रोशनी न पड़ने दें।'
          : 'The photo is too bright. Avoid direct light on the prescription.',
    RxPhotoProblem.tooSmall =>
      hi ? 'पर्चा बहुत छोटा दिख रहा है। फ़ोन पास लाएँ।' : 'The prescription looks too small. Hold the phone closer.',
  };

  /// Why sending or checking failed.
  String failure(RxFailure failure) => switch (failure) {
    RxFailure.network =>
      hi
          ? 'फ़ोटो नहीं भेजी जा सकी। इंटरनेट देखकर दोबारा कोशिश करें।'
          : 'The photo could not be sent. Check the internet and try again.',
    RxFailure.notAPhoto =>
      hi ? 'यह फ़ोटो खुल नहीं सकी। कृपया फिर से लें।' : 'This photo could not be opened. Please take it again.',
    RxFailure.tooLarge =>
      hi ? 'फ़ोटो बहुत बड़ी है। कृपया फिर से लें।' : 'The photo is too large. Please take it again.',
    RxFailure.tooManyToday =>
      hi
          ? 'आज बहुत फ़ोटो भेजी गईं। कल फिर कोशिश करें या ANM से बात करें।'
          : 'Too many photos today. Try again tomorrow or talk to your ANM.',
    RxFailure.signIn =>
      hi
          ? 'फ़ोटो नहीं भेजी जा सकी। कृपया फिर से भेजें। बार-बार ऐसा हो तो फिर से साइन इन करें।'
          : 'The photo could not be sent. Please send it again. If this keeps happening, sign in again.',
    RxFailure.unavailable =>
      hi
          ? 'पर्चे की फ़ोटो अभी नहीं भेजी जा सकती। थोड़ी देर बाद कोशिश करें।'
          : 'Prescription photos cannot be sent right now. Please try again later.',
    RxFailure.cameraUnavailable =>
      hi
          ? 'कैमरा उपलब्ध नहीं है। फ़ोन की कैमरा अनुमति जाँचें।'
          : 'Camera is unavailable. Check camera access on your phone.',
    RxFailure.photoFailed => hi ? 'फ़ोटो नहीं ली जा सकी। फिर कोशिश करें।' : 'Could not take a photo. Please try again.',
  };

  /// A photo's state: a short title for the list, and a sentence for the newest photo.
  String stateTitle(RxPhotoState state) => switch (state) {
    RxPhotoState.received => hi ? 'जाँच का इंतज़ार' : 'Waiting for review',
    RxPhotoState.checked => hi ? 'ANM ने जाँच ली' : 'Checked by your ANM',
    RxPhotoState.sendClearer => hi ? 'नई फ़ोटो चाहिए' : 'New photo needed',
    RxPhotoState.talkToAnm => hi ? 'ANM से बात करें' : 'Talk to your ANM',
  };

  String stateBody(RxPhotoState state) => switch (state) {
    RxPhotoState.received =>
      hi
          ? 'आपका पर्चा मिल गया है। आपकी ANM इसे जाँचेंगी।'
          : 'Your prescription has been received. Your ANM will check it.',
    RxPhotoState.checked => hi ? 'आपकी ANM ने आपका पर्चा जाँच लिया है।' : 'Your ANM has checked your prescription.',
    RxPhotoState.sendClearer =>
      hi ? 'कृपया अपने पर्चे की साफ़ फ़ोटो फिर से भेजें।' : 'Please send a clearer photo of your prescription.',
    RxPhotoState.talkToAnm =>
      hi
          ? 'यह पर्चा इस्तेमाल नहीं हो सका। कृपया अपनी ANM से बात करें।'
          : 'This prescription could not be used. Please talk to your ANM.',
  };

  static const _hi = RxTexts._(
    hi: true,
    title: 'पर्चे की फ़ोटो भेजें',
    back: 'वापस',
    emergency: '108 इमरजेंसी',
    lockedTitle: 'पहले अपना पर्चा भेजें',
    lockedBody:
        'ANM या CHO आपका पर्चा जाँचेंगी। उसके बाद आपकी दवाइयाँ और रिमाइंडर खुलेंगे। '
        'अस्पताल, योजनाएँ और 108 अभी भी इस्तेमाल कर सकते हैं।',
    lockedBodyWithChat:
        'ANM या CHO आपका पर्चा जाँचेंगी। उसके बाद सेहत साथी चैट, दवाइयाँ और रिमाइंडर खुलेंगे। '
        'अस्पताल, योजनाएँ और 108 अभी भी इस्तेमाल कर सकते हैं।',
    medicinesLockedTitle: 'दवाइयाँ पर्चा जाँचने के बाद दिखेंगी',
    medicinesLockedBody: 'ANM या CHO के आपका पर्चा जाँचने के बाद यहाँ आपकी दवाइयाँ और रिमाइंडर दिखेंगे।',
    goToPrescription: 'पर्चा भेजें',
    takePhoto: 'फ़ोटो लें',
    takeClearerPhoto: 'साफ़ फ़ोटो लें',
    takeAgain: 'फिर से लें',
    send: 'भेजें',
    opening: 'कैमरा खुल रहा है…',
    sending: 'फ़ोटो भेजी जा रही है…',
    tipWhole: 'पूरा पर्चा फ़ोटो में आए, रोशनी अच्छी हो।',
    tipFlat: 'पर्चे को समतल जगह पर सीधा रखें।',
    previewQuestion: 'क्या पूरा पर्चा साफ़ दिख रहा है?',
    sent: 'फ़ोटो मिल गई। आपकी ANM इसे जाँचेंगी।',
    retake: 'फ़ोटो साफ़ नहीं है। कृपया दोबारा लें।',
    checkAgain: 'फिर देखें',
    checking: 'देख रहे हैं…',
    statusFailed: 'अभी जानकारी नहीं मिल सकी। थोड़ी देर बाद फिर देखें।',
    yourPhotos: 'आपकी फ़ोटो',
    photoAlt: 'आपके पर्चे की फ़ोटो',
    anmNote: 'ANM का संदेश',
    seeStatus: 'देखें',
    ok: 'ठीक है',
  );

  static const _en = RxTexts._(
    hi: false,
    title: 'Send a photo of your prescription',
    back: 'Back',
    emergency: '108 Emergency',
    lockedTitle: 'First, send your prescription',
    lockedBody:
        'Your ANM or CHO will check your prescription. Then your medicines and reminders open. '
        'Hospitals, schemes and 108 can be used now.',
    lockedBodyWithChat:
        'Your ANM or CHO will check your prescription. Then Sehat Saathi chat, your medicines and reminders open. '
        'Hospitals, schemes and 108 can be used now.',
    medicinesLockedTitle: 'Medicines show after your prescription is checked',
    medicinesLockedBody: 'Once your ANM or CHO has checked your prescription, your medicines and reminders show here.',
    goToPrescription: 'Send prescription',
    takePhoto: 'Take photo',
    takeClearerPhoto: 'Take a clearer photo',
    takeAgain: 'Take again',
    send: 'Send',
    opening: 'Opening the camera…',
    sending: 'Sending the photo…',
    tipWhole: 'The whole prescription in the photo, in good light.',
    tipFlat: 'Keep the prescription flat and straight.',
    previewQuestion: 'Can you see the whole prescription clearly?',
    sent: 'Photo received. Your ANM will check it.',
    retake: 'The photo is not clear. Please take it again.',
    checkAgain: 'Check again',
    checking: 'Checking…',
    statusFailed: 'Could not get the status now. Please check again in a while.',
    yourPhotos: 'Your photos',
    photoAlt: 'Photo of your prescription',
    anmNote: 'Message from your ANM',
    seeStatus: 'See',
    ok: 'OK',
  );
}

RxTexts rxTextsFor(String lang) => lang == 'hi' ? RxTexts._hi : RxTexts._en;
