import '../../../../core/usecase/usecase.dart';
import '../entities/app_notification.dart';
import '../repositories/notifications_repository.dart';

class WatchNotifications
    implements StreamUseCase<List<AppNotification>, NoParams> {
  WatchNotifications(this._repository);

  final NotificationsRepository _repository;

  @override
  Stream<List<AppNotification>> call(NoParams params) {
    return _repository.watchNotifications();
  }
}
