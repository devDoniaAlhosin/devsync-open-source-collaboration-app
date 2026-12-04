import 'package:flutter/material.dart';

import '../../../app/app_routes.dart';
import '../../../core/widgets/ds_toast.dart';
import 'screens/public_profile_screen.dart';

/// Opens the read-only public profile for [userId].
void openPublicProfile(
  BuildContext context, {
  required String userId,
  String? fallbackName,
}) {
  final uid = userId.trim();
  if (uid.isEmpty) {
    showDsToast(
      context,
      'This maintainer has no linked DevSync account yet.',
      tone: DsToastTone.error,
    );
    return;
  }

  Navigator.of(context).pushNamed(
    AppRoutes.publicProfile,
    arguments: PublicProfileArgs(
      userId: uid,
      fallbackName: (fallbackName ?? '').trim().isEmpty
          ? 'Developer'
          : fallbackName!.trim(),
    ),
  );
}
