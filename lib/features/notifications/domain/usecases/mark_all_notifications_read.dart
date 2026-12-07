import '../../../../core/result/result.dart';
import '../../../../core/usecase/usecase.dart';
import '../repositories/notifications_repository.dart';

class MarkAllNotificationsRead implements UseCase<void, NoParams> {
  MarkAllNotificationsRead(this._repository);

  final NotificationsRepository _repository;

  @override
  Future<Result<void>> call(NoParams params) {
    return _repository.markAllRead();
  }
}
