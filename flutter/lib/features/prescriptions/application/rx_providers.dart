import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/prescriptions/data/rx_api.dart';
import 'package:sehat_saathi/features/prescriptions/data/rx_approval_store.dart';

final rxApiProvider = Provider<RxApi>((ref) => RxApi(ref.watch(apiClientProvider)));

final rxApprovalStoreProvider = Provider<RxApprovalStore>((ref) => const RxApprovalStore());

/// Until Manoj confirms (25 Dec 2026), the chat stays locked with the medicines until a CHO approves the
/// prescription: the 23 Dec call said "no chat until verified", while the delivery plan's patient journey shows
/// "Ask a question" at any time. Set to false to keep the chat open before approval.
const lockChatUntilApproved = true;
