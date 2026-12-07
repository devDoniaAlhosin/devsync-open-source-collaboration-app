import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/result.dart';
import '../../../../core/usecase/usecase.dart';
import '../../domain/entities/app_notification.dart';
import '../../domain/repositories/notifications_repository.dart';
import '../../domain/usecases/mark_all_notifications_read.dart';
import '../../domain/usecases/mark_notification_read.dart';
import '../../domain/usecases/watch_notifications.dart';

part 'notifications_state.dart';

class NotificationsCubit extends Cubit<NotificationsState> {
  NotificationsCubit({
    required NotificationsRepository repository,
    required WatchNotifications watchNotifications,
    required MarkNotificationRead markNotificationRead,
    required MarkAllNotificationsRead markAllNotificationsRead,
  }) : _repository = repository,
       _watchNotifications = watchNotifications,
       _markNotificationRead = markNotificationRead,
       _markAllNotificationsRead = markAllNotificationsRead,
       super(const NotificationsInitial());

  final NotificationsRepository _repository;
  final WatchNotifications _watchNotifications;
  final MarkNotificationRead _markNotificationRead;
  final MarkAllNotificationsRead _markAllNotificationsRead;

  StreamSubscription<List<AppNotification>>? _sub;
  bool _markedAllOnOpen = false;

  /// Loads inbox (fetch first so the screen never sticks on the spinner),
  /// then watches for live updates. Marks everything read once opened.
  Future<void> load() async {
    await _sub?.cancel();
    _markedAllOnOpen = false;
    emit(const NotificationsLoading());

    final initial = await _repository.getNotifications();
    if (isClosed) return;

    switch (initial) {
      case Success(:final data):
        emit(NotificationsLoaded(items: data));
        unawaited(_markAllReadOnce());
      case FailureResult(:final failure):
        emit(NotificationsFailure(failure.message));
    }

    _sub = _watchNotifications(const NoParams()).listen(
      (items) {
        if (isClosed) return;
        emit(NotificationsLoaded(items: items));
        unawaited(_markAllReadOnce());
      },
      onError: (_) {
        if (isClosed) return;
        // Keep fetched list if we already have one.
        if (state is! NotificationsLoaded) {
          emit(const NotificationsFailure('Could not load inbox'));
        }
      },
    );
  }

  Future<void> _markAllReadOnce() async {
    if (_markedAllOnOpen || isClosed) return;
    _markedAllOnOpen = true;

    final current = state;
    if (current is NotificationsLoaded) {
      final hasUnread = current.items.any((item) => !item.read);
      if (hasUnread) {
        emit(
          current.copyWith(
            items: [
              for (final item in current.items) item.copyWith(read: true),
            ],
          ),
        );
      }
    }

    await _markAllNotificationsRead(const NoParams());
  }

  Future<void> markRead(String id) async {
    final current = state;
    if (current is! NotificationsLoaded) return;

    final result = await _markNotificationRead(
      MarkNotificationReadParams(id),
    );
    if (result is! Success) return;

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
