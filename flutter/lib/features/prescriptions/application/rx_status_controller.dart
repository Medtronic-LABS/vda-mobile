import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_providers.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';

/// The patient's prescription status from the reader, and whether the app is unlocked.
class RxStatusState {
  const RxStatusState({this.approved, this.photos = const [], this.loading = false, this.failure, this.decided});

  /// True once a CHO has approved a prescription. Null until the phone or the server has said; the app stays
  /// locked until it is true (23 Dec 2026, Manoj: activation after the CHO's review).
  final bool? approved;

  /// The recent photos, newest first.
  final List<RxRecentPhoto> photos;

  /// A status check is running.
  final bool loading;

  /// Why the last check failed; null after a successful one.
  final RxFailure? failure;

  /// A photo the ANM decided on while the app was open (it was waiting at an earlier check of this run), until the
  /// patient dismisses the banner. Decisions made while the app was closed come as notifications (later).
  final RxRecentPhoto? decided;

  bool get locked => approved != true;
  RxRecentPhoto? get latest => photos.isEmpty ? null : photos.first;

  RxStatusState copyWith({
    bool? Function()? approved,
    List<RxRecentPhoto>? photos,
    bool? loading,
    RxFailure? Function()? failure,
    RxRecentPhoto? Function()? decided,
  }) => RxStatusState(
    approved: approved != null ? approved() : this.approved,
    photos: photos ?? this.photos,
    loading: loading ?? this.loading,
    failure: failure != null ? failure() : this.failure,
    decided: decided != null ? decided() : this.decided,
  );
}

final rxStatusControllerProvider = NotifierProvider<RxStatusController, RxStatusState>(RxStatusController.new);

/// Reads the remembered approval at start, then asks the server; the shell asks again every minute while the app
/// is locked and visible, and when it comes back to the front. A new account starts from scratch.
class RxStatusController extends Notifier<RxStatusState> {
  int _generation = 0;

  /// The check in progress, shared by every caller that asks while it runs.
  Future<void>? _running;

  @override
  RxStatusState build() {
    ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    _generation++;
    _running = null;
    return const RxStatusState();
  }

  String? get _userId => ref.read(authControllerProvider).user?.id;

  /// The build and the account a call began in. A call whose build or account has changed drops its result: the
  /// account is read directly, as this controller notices a new account only when it is next rebuilt.
  (int, String?) get _owner => (_generation, _userId);

  /// Still the same build and account, and not disposed (signed out, say) since the call began.
  bool _isCurrent((int, String?) owner) => ref.mounted && owner == _owner;

  /// At sign-in: the approval remembered on the phone, then the server.
  Future<void> start() async {
    await loadRemembered();
    await refresh();
  }

  /// An approval remembered on the phone unlocks at once, without the network.
  Future<void> loadRemembered() async {
    final userId = _userId;
    if (userId == null) return;
    final owner = _owner;
    var remembered = false;
    try {
      remembered = await ref.read(rxApprovalStoreProvider).read(userId);
    } catch (_) {
      // A storage failure only means waiting for the server.
    }
    if (!_isCurrent(owner)) return;
    if (remembered && state.approved != true) state = state.copyWith(approved: () => true);
  }

  /// The banner goes away.
  void dismissDecided() => state = state.copyWith(decided: () => null);

  /// The newest photo that was waiting at the last check and is decided now.
  RxRecentPhoto? _newlyDecided(RxStatus status) {
    final waiting = {
      for (final photo in state.photos)
        if (photo.id != null && photo.state == RxPhotoState.received) photo.id,
    };
    for (final photo in status.photos) {
      if (waiting.contains(photo.id) && photo.state != RxPhotoState.received) return photo;
    }
    return null;
  }

  /// Asks the server once; a caller that asks while a check runs waits for that same check. A failed check keeps
  /// what was known, so an approved patient stays unlocked when offline.
  Future<void> refresh() {
    if (!ref.mounted) return Future.value();
    final userId = _userId;
    if (userId == null) return Future.value();
    return _running ??= _refresh(userId, _owner);
  }

  /// After a photo was sent: a check that began before it may not list it, so it is waited for and a new one runs.
  Future<void> refreshAfterUpload() async {
    if (_running case final running?) await running;
    await refresh();
  }

  Future<void> _refresh(String userId, (int, String?) owner) async {
    state = state.copyWith(loading: true);
    try {
      final status = await ref.read(rxApiProvider).status();
      if (!_isCurrent(owner)) return;
      // Only the server's own "approved": false locks an unlocked app again; silence keeps what was known.
      final approved = status.approved ?? state.approved ?? false;
      state = RxStatusState(approved: approved, photos: status.photos, decided: _newlyDecided(status) ?? state.decided);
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
      if (_isCurrent(owner)) state = state.copyWith(loading: false, failure: () => error.failure);
    } catch (_) {
      if (_isCurrent(owner)) state = state.copyWith(loading: false, failure: () => RxFailure.unavailable);
    } finally {
      if (_isCurrent(owner)) _running = null;
    }
  }
}
