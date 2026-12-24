import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The service picked in "find a service" ("xray"), or null: shared by the Hospitals tab and the card under a chat
/// reply, so "see all on the map" in the chat opens the tab on the same service.
final selectedServiceProvider = NotifierProvider<SelectedServiceController, String?>(SelectedServiceController.new);

class SelectedServiceController extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? serviceId) => state = serviceId;
}

/// The phone's clock, for "Open now" and "Opens Tuesday 2 PM". Tests set a fixed time.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Asks the app's shell to show the Hospitals tab: each call is a new request (the chat card's "see all").
final openHospitalsProvider = NotifierProvider<OpenHospitalsController, int>(OpenHospitalsController.new);

class OpenHospitalsController extends Notifier<int> {
  @override
  int build() => 0;

  void open() => state++;
}
