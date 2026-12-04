import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/public_profile_view.dart';
import '../../domain/usecases/get_public_profile.dart';

sealed class PublicProfileState {
  const PublicProfileState();
}

final class PublicProfileInitial extends PublicProfileState {
  const PublicProfileInitial();
}

final class PublicProfileLoading extends PublicProfileState {
  const PublicProfileLoading();
}

final class PublicProfileLoaded extends PublicProfileState {
  const PublicProfileLoaded(this.view);

  final PublicProfileView view;
}

final class PublicProfileFailure extends PublicProfileState {
  const PublicProfileFailure(this.message);

  final String message;
}

class PublicProfileCubit extends Cubit<PublicProfileState> {
  PublicProfileCubit({required GetPublicProfile getPublicProfile})
    : _getPublicProfile = getPublicProfile,
      super(const PublicProfileInitial());

  final GetPublicProfile _getPublicProfile;

  Future<void> load({
    required String userId,
    String fallbackName = 'Developer',
  }) async {
    emit(const PublicProfileLoading());
    final result = await _getPublicProfile(
      GetPublicProfileParams(uid: userId, fallbackName: fallbackName),
    );
    if (isClosed) return;
    result.fold(
      (Failure failure) => emit(PublicProfileFailure(failure.message)),
      (view) => emit(PublicProfileLoaded(view)),
    );
  }
}
