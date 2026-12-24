import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The app's UI language: 'hi' (default) or 'en' (PWA App.tsx:88).
class LanguageController extends Notifier<String> {
  @override
  String build() => 'hi';

  void set(String lang) => state = lang;
}

final languageProvider = NotifierProvider<LanguageController, String>(LanguageController.new);
