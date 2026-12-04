import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/result.dart';
import '../../../../core/usecase/usecase.dart';
import '../../domain/entities/app_notification.dart';
import '../../domain/usecases/mark_notification_read.dart';
import '../../domain/usecases/watch_notifications.dart';

part 'notifications_state.dart';

class NotificationsCubit extends Cubit<NotificationsState> {
  NotificationsCubit({
    required WatchNotifications watchNotifications,
    required MarkNotificationRead markNotificationRead,
  }) : _watchNotifications = watchNotifications,
       _markNotificationRead = markNotificationRead,
       super(const NotificationsInitial());

  final WatchNotifications _watchNotifications;
  final MarkNotificationRead _markNotificationRead;

  StreamSubscription<List<AppNotification>>? _sub;

  /// Starts (or restarts) the live inbox subscription.
  Future<void> load() async {
    await _sub?.cancel();
    emit(const NotificationsLoading());
    _sub = _watchNotifications(const NoParams()).listen(
      (items) {
        if (isClosed) return;
        emit(NotificationsLoaded(items: items));
      },
      onError: (_) {
        if (isClosed) return;
        emit(const NotificationsFailure('Could not load inbox'));
      },
    );
  }

  Future<void> markRead(String id) async {
    final current = state;
    if (current is! NotificationsLoaded) return;

    final result = await _markNotificationRead(
      MarkNotificationReadParams(id),
    );
    if (result is! Success) return;

    // Optimistic; stream will confirm shortly.
    emit(
      current.copyWith(
        items: [
          for (final item in current.items)
            if (item.id == id) item.copyWith(read: true) else item,
        ],
      ),
    );
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
