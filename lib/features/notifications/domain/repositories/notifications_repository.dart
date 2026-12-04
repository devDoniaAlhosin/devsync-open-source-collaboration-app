import '../../../../core/result/result.dart';
import '../entities/app_notification.dart';

abstract class NotificationsRepository {
  Future<Result<List<AppNotification>>> getNotifications();
  Future<Result<void>> markRead(String notificationId);

  /// Live inbox list so new items appear without leaving the screen.
  Stream<List<AppNotification>> watchNotifications();

  /// Live signal for the app-bar bell dot.
  Stream<bool> watchHasUnread();
}
