# Prompt Quality Dashboard

## Goal and acceptance criteria

Provide a developer-only Prompt Quality dashboard that compares immutable
prompt-version feedback with real aggregated backend metrics, never exposes
other contributors' feedback, and never triggers matching or writes feedback.

## Current findings

- The existing screen reads only the current user's `feedbacks` documents and
  is accessible from Settings without authorization.
- The matching API response supplies a prompt version. Cached match decks
  previously discarded it and a local preference could wrongly label feedback;
  this is now corrected.
- The deployed sibling backend (`devsync_backend`) has Firebase Admin, Gemini,
  and authenticated `/matches/generate`, but no prompt-quality endpoint.
- Neither repository defines a developer/admin custom claim, trusted aggregate
  analytics endpoint, prompt-version registry, or generation-duration telemetry.
- Firestore rules correctly prevent a client from reading other users'
  feedback, so client-side aggregation must not be added.

## Plan

1. Inspect match cache/version attribution, navigation, auth, and backend API
   capabilities. **Completed**
2. Preserve immutable prompt-version attribution through the match cache and
   feedback flow. **Completed**
3. Obtain authority to change `devsync_backend`, then add a server-verified
   admin-only aggregate endpoint plus telemetry and prompt-version metadata.
4. Replace the contributor-facing implementation with a Cubit-driven developer
   dashboard and gate Settings/route access with the same server-side claim.
5. Add focused aggregation, API, state, and widget tests; run complete checks.

## Modified files

- `IMPLEMENTATION_PLAN.md`
- `lib/features/matching/data/datasources/matching_cache_data_source.dart`
- `lib/features/matching/data/repositories/matching_repository_impl.dart`
- `lib/features/matching/presentation/cubit/matching_cubit.dart`
- `lib/core/di/injection.dart`
- `lib/features/matching/presentation/screens/prompt_quality_screen.dart`
- `test/features/matching/data/repositories/matching_repository_impl_test.dart`

## Validation

- `dart format` passed for the changed source and tests.
- Targeted Flutter tests passed (17).
- Targeted analysis has one pre-existing Flutter SDK migration info diagnostic:
  `package:flutter/material.dart` is deprecated in favor of `material_ui`.

## Exact next action

Get approval and a writable checkout/deployment path for the sibling
`devsync_backend` repository. Then implement the trusted aggregation endpoint,
admin custom claim check, prompt-version registry, and duration telemetry before
wiring the Flutter dashboard to it.
