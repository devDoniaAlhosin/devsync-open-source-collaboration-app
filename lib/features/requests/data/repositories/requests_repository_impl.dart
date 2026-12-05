import 'dart:async';
import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/result/result.dart';
import '../../../notifications/data/datasources/notifications_remote_data_source.dart';
import '../../../notifications/data/datasources/notify_remote_data_source.dart';
import '../../domain/entities/collaboration_request.dart';
import '../../domain/repositories/requests_repository.dart';
import '../datasources/requests_remote_data_source.dart';

class RequestsRepositoryImpl implements RequestsRepository {
  RequestsRepositoryImpl({
    required RequestsRemoteDataSource remoteDataSource,
    NotifyRemoteDataSource? notifyRemoteDataSource,
    NotificationsRemoteDataSource? notificationsRemoteDataSource,
  }) : _remote = remoteDataSource,
       _notify = notifyRemoteDataSource,
       _inbox = notificationsRemoteDataSource;

  final RequestsRemoteDataSource _remote;
  final NotifyRemoteDataSource? _notify;
  final NotificationsRemoteDataSource? _inbox;

  @override
  Future<Result<List<RequestItem>>> getRequests() async {
    try {
      return Success(await _remote.fetchRequests());
    } on FirebaseException catch (e) {
      return _firebaseFailure(e);
    } catch (_) {
      return const FailureResult(UnexpectedFailure());
    }
  }

  @override
  Stream<bool> watchHasPendingReceived() => _remote.watchHasPendingReceived();

  @override
  Future<Result<Set<String>>> getUnavailableProjectIds() async {
    try {
      return Success(await _remote.fetchUnavailableProjectIds());
    } on FirebaseException catch (e) {
      return _firebaseFailure(e);
    } catch (_) {
      return const FailureResult(UnexpectedFailure());
    }
  }

  @override
  Future<Result<RequestItem>> createRequest({required RequestItem item}) async {
    try {
      final created = await _remote.createRequest(item: item);
      final ownerId = created.ownerId?.trim() ?? '';
      final projectLabel = created.title.trim().isEmpty
          ? 'your project'
          : created.title.trim();
      final senderLabel = (created.displayName.trim().isEmpty)
          ? 'Someone'
          : created.displayName.trim();

      // Peer inbox (survives /notify failure). Same doc id as Admin → no dup.
      await _writeInbox(
        recipientUid: ownerId,
        type: 'request_received',
        title: 'New collaboration request',
        body: '$senderLabel wants to join $projectLabel',
        requestId: created.id,
        projectId: created.projectId,
      );
      unawaitedNotify(
        requestId: created.id,
        event: 'request_received',
      );
      // Contributor confirmation (Admin inbox + FCM; rules block self peer-write).
      unawaitedNotify(
        requestId: created.id,
        event: 'request_sent',
      );
      return Success(created);
    } on ArgumentError catch (error) {
      return FailureResult(
        ValidationFailure(error.message?.toString() ?? 'Invalid request'),
      );
    } on StateError catch (error) {
      return FailureResult(ValidationFailure(error.message));
    } on FirebaseException catch (el) {
      return _firebaseFailure(el);
    } catch (_) {
      return const FailureResult(UnexpectedFailure());
    }
  }

  @override
  Future<Result<RequestItem>> updateStatus({
    required String requestId,
    required RequestStatus status,
  }) async {
    try {
      final updated = await _remote.updateStatus(
        requestId: requestId,
        status: status,
      );
      final senderId = updated.senderId?.trim() ?? '';
      final projectLabel = updated.title.trim().isEmpty
          ? 'the project'
          : updated.title.trim();

      if (status == RequestStatus.accepted) {
        await _writeInbox(
          recipientUid: senderId,
          type: 'request_accepted',
          title: 'Request accepted',
          body: 'You were accepted on $projectLabel',
          requestId: updated.id,
          projectId: updated.projectId,
        );
        unawaitedNotify(
          requestId: requestId,
          event: 'request_accepted',
        );
      } else if (status == RequestStatus.declined) {
        await _writeInbox(
          recipientUid: senderId,
          type: 'request_declined',
          title: 'Request declined',
          body: 'Your request for $projectLabel was declined',
          requestId: updated.id,
          projectId: updated.projectId,
        );
        unawaitedNotify(
          requestId: requestId,
          event: 'request_declined',
        );
      }
      return Success(updated);
    } on StateError catch (e) {
      return FailureResult(NotFoundFailure(e.message));
    } on ArgumentError catch (e) {
      return FailureResult(
        ValidationFailure(e.message?.toString() ?? 'Invalid status'),
      );
    } on FirebaseException catch (e) {
      return _firebaseFailure(e);
    } catch (_) {
      return const FailureResult(UnexpectedFailure());
    }
  }

  Future<void> _writeInbox({
    required String recipientUid,
    required String type,
    required String title,
    required String body,
    required String requestId,
    required String projectId,
  }) async {
    final inbox = _inbox;
    if (inbox == null || recipientUid.isEmpty || requestId.isEmpty) {
      log(
        'skip inbox write inboxNull=${inbox == null} '
        'recipient=$recipientUid requestId=$requestId type=$type',
        name: 'RequestsRepositoryImpl',
      );
      return;
    }
    try {
      await inbox.createInboxItem(
        recipientUid: recipientUid,
        type: type,
        title: title,
        body: body,
        requestId: requestId,
        projectId: projectId,
      );
    } on Object catch (error, stackTrace) {
      log(
        'inbox write failed type=$type recipient=$recipientUid',
        error: error,
        stackTrace: stackTrace,
        name: 'RequestsRepositoryImpl',
      );
    }
  }

  void unawaitedNotify({
    required String requestId,
    required String event,
  }) {
    final notify = _notify;
    if (notify == null) return;
    unawaited(
      notify
          .notifyRequestEvent(requestId: requestId, event: event)
          .then((_) {})
          .catchError((Object error, StackTrace stackTrace) {
            log(
              'notify failed event=$event requestId=$requestId',
              error: error,
              stackTrace: stackTrace,
              name: 'RequestsRepositoryImpl',
            );
          }),
    );
  }

  FailureResult<T> _firebaseFailure<T>(FirebaseException e) {
    switch (e.code) {
      case 'permission-denied':
        return const FailureResult(PermissionFailure());
      case 'unavailable':
      case 'deadline-exceeded':
        return const FailureResult(NetworkFailure());
      default:
        return const FailureResult(UnexpectedFailure());
    }
  }
}
