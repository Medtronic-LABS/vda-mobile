import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_providers.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';

/// The patient's prescription status from the reader, and whether the app is unlocked.
class RxStatusState {
  const RxStatusState({this.approved, this.photos = const [], this.loading = false, this.failure});

  /// True once a CHO has approved a prescription. Null until the phone or the server has said; the app stays
  /// locked until it is true (23 Dec 2026, Manoj: activation after the CHO's review).
  final bool? approved;

  /// The recent photos, newest first.
  final List<RxRecentPhoto> photos;

  /// A status check is running.
  final bool loading;

  /// Why the last check failed; null after a successful one.
  final RxFailure? failure;

  bool get locked => approved != true;
  RxRecentPhoto? get latest => photos.isEmpty ? null : photos.first;

  RxStatusState copyWith({
    bool? Function()? approved,
    List<RxRecentPhoto>? photos,
    bool? loading,
    RxFailure? Function()? failure,
  }) => RxStatusState(
    approved: approved != null ? approved() : this.approved,
    photos: photos ?? this.photos,
    loading: loading ?? this.loading,
    failure: failure != null ? failure() : this.failure,
  );
}

final rxStatusControllerProvider = NotifierProvider<RxStatusController, RxStatusState>(RxStatusController.new);

/// Reads the remembered approval at start, then asks the server; the shell asks again every minute while the app
/// is locked and visible, and when it comes back to the front. A new account starts from scratch.
class RxStatusController extends Notifier<RxStatusState> {
  int _generation = 0;

  @override
  RxStatusState build() {
    ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    _generation++;
    return const RxStatusState();
  }

  String? get _userId => ref.read(authControllerProvider).user?.id;

  /// At sign-in: the approval remembered on the phone, then the server.
  Future<void> start() async {
    await loadRemembered();
    await refresh();
  }

  /// An approval remembered on the phone unlocks at once, without the network.
  Future<void> loadRemembered() async {
    final userId = _userId;
    if (userId == null) return;
    final generation = _generation;
    var remembered = false;
    try {
      remembered = await ref.read(rxApprovalStoreProvider).read(userId);
    } catch (_) {
      // A storage failure only means waiting for the server.
    }
    if (generation != _generation) return;
    if (remembered && state.approved != true) state = state.copyWith(approved: () => true);
  }

  /// Asks the server once; a check already running is not repeated. A failed check keeps what was known, so an
  /// approved patient stays unlocked when offline.
  Future<void> refresh() async {
    final userId = _userId;
    if (userId == null || state.loading) return;
    final generation = _generation;
    state = state.copyWith(loading: true);
    try {
      final status = await ref.read(rxApiProvider).status();
      if (generation != _generation) return;
      // Only the server's own "approved": false locks an unlocked app again; silence keeps what was known.
      final approved = status.approved ?? state.approved ?? false;
      state = RxStatusState(approved: approved, photos: status.photos);
      final store = ref.read(rxApprovalStoreProvider);
      try {
        if (approved) {
          await store.save(userId);
        } else if (status.approved == false) {
          await store.remove(userId);
        }
      } catch (_) {
        // The flag is only a convenience for offline starts.
      }
    } on RxApiException catch (error) {
      if (generation == _generation) state = state.copyWith(loading: false, failure: () => error.failure);
    } catch (_) {
      if (generation == _generation) state = state.copyWith(loading: false, failure: () => RxFailure.unavailable);
    }
  }
}
