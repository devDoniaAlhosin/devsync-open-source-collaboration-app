import 'package:flutter/material.dart';

import '../../../app/app_routes.dart';
import '../../../core/di/injection.dart';
import '../../../core/notifications/fcm_service.dart';
import '../../../core/usecase/usecase.dart';
import '../../../core/widgets/ds_toast.dart';
import '../../profile/domain/usecases/get_profile.dart';
import '../domain/entities/collaboration_request.dart';
import '../domain/usecases/create_request.dart';
import 'screens/notification_permission_screen.dart';
import 'widgets/request_join_sheet.dart';

/// Saves the collaboration request (Firestore) before showing the success step.
Future<bool> presentCollaborationRequestFlow(
  BuildContext context, {
  required String projectName,
  required String maintainerName,
  String? initials,
  String? projectId,
  String? ownerId,
  List<String> projectSkills = const [],
  int matchPercent = 0,
}) async {
  final resolvedProjectId = projectId?.trim();
  final resolvedOwnerId = ownerId?.trim();

  if (resolvedProjectId == null ||
      resolvedProjectId.isEmpty ||
      resolvedOwnerId == null ||
      resolvedOwnerId.isEmpty) {
    showDsToast(
      context,
      'This project is missing its project or maintainer account ID. '
      'A request cannot be sent yet.',
      tone: DsToastTone.error,
    );
    return false;
  }

  final profileResult = await getIt<GetProfile>()(const NoParams());
  if (!context.mounted) return false;
  final contributorSkills = profileResult.fold<List<String>>((failure) {
    showDsToast(
      context,
      'Could not load your profile skills: ${failure.message}',
      tone: DsToastTone.warning,
    );
    return const [];
  }, (profile) => profile.skills);

  // Initials/name/stats are stamped from the sender profile in createRequest.
  // Do not use the project title for initials (that produced "DC" for
  // "DevSync Charts Kit" and hid the real contributor).
  final requestItem = RequestItem(
    projectId: resolvedProjectId,
    ownerId: resolvedOwnerId,
    initials: initials?.trim().isNotEmpty == true ? initials!.trim() : '',
    title: projectName,
    subtitle: 'Pending',
    status: RequestStatus.pending,
    type: RequestType.sent,
    targetName: projectName,
    matchPercent: matchPercent,
  );

  // Use the use case directly — do not open/close a factory RequestsCubit
  // (that would close the Requests tab cubit if it shared an instance).
  final createRequest = getIt<CreateRequest>();
  final result = await showRequestJoinSheet(
    context,
    item: requestItem,
    maintainerName: maintainerName,
    contributorSkills: contributorSkills,
    projectSkills: projectSkills,
    onSend: (message) => createRequest(
      CreateRequestParams(item: requestItem.copyWith(message: message)),
    ),
  );

  if (!context.mounted || result == null) return false;

  // Soft-ask only when OS push is off; otherwise go straight to Requests.
  final fcm = getIt.isRegistered<FcmService>() ? getIt<FcmService>() : null;
  final alreadyAllowed = fcm != null && await fcm.isPushAuthorized();
  if (!context.mounted) return true;

  if (alreadyAllowed) {
    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.home,
      (route) => false,
      arguments: NotificationPermissionScreen.requestsTabIndex,
    );
    return true;
  }

  await Navigator.of(context).pushNamed(
    AppRoutes.notificationPermission,
    arguments: NotificationPermissionArgs(
      maintainerName: result.maintainerName,
      projectName: result.projectName,
    ),
  );

  return true;
}
