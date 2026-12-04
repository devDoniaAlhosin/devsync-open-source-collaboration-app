import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/result/result.dart';
import '../../../notifications/data/datasources/notify_remote_data_source.dart';
import '../../domain/entities/project.dart';
import '../../domain/entities/project_contributor.dart';
import '../../domain/entities/project_stats.dart';
import '../../domain/repositories/projects_repository.dart';
import '../datasources/projects_remote_data_source.dart';
import '../mappers/projects_failure_mapper.dart';

class ProjectsRepositoryImpl implements ProjectsRepository {
  ProjectsRepositoryImpl({
    required ProjectsRemoteDataSource remote,
    NotifyRemoteDataSource? notifyRemoteDataSource,
    @visibleForTesting Future<Project> Function(Project project)? upsertOverride,
  }) : _remote = remote,
       _notify = notifyRemoteDataSource,
       _upsertOverride = upsertOverride;

  final ProjectsRemoteDataSource _remote;
  final NotifyRemoteDataSource? _notify;
  final Future<Project> Function(Project project)? _upsertOverride;

  @override
  Future<Result<List<Project>>> getProjects() {
    return _guard(_remote.fetchProjects);
  }

  @override
  Future<Result<Project>> getProject(String projectId) {
    if (projectId.trim().isEmpty) {
      return Future.value(
        const FailureResult<Project>(
          ValidationFailure('Project id is required'),
        ),
      );
    }
    return _guard(() => _remote.fetchProject(projectId));
  }

  @override
  Future<Result<ProjectStats>> getStats(String projectId) {
    if (projectId.trim().isEmpty) {
      return Future.value(
        const FailureResult<ProjectStats>(
          ValidationFailure('Project id is required'),
        ),
      );
    }
    return _guard(() => _remote.fetchStats(projectId));
  }

  @override
  Future<Result<Project>> upsert(Project project) async {
    final title = project.title.trim();
    if (title.isEmpty) {
      return Future.value(
        const FailureResult<Project>(
          ValidationFailure('Project title is required', field: 'title'),
        ),
      );
    }
    if (project.description.trim().isEmpty) {
      return Future.value(
        const FailureResult<Project>(
          ValidationFailure(
            'Describe what you are building',
            field: 'description',
          ),
        ),
      );
    }

    final uri = Uri.tryParse(project.githubUrl.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        !uri.host.toLowerCase().contains('github.com')) {
      return Future.value(
        const FailureResult<Project>(
          ValidationFailure(
            'Use a valid github.com repository link',
            field: 'githubUrl',
          ),
        ),
      );
    }
    if (project.techStack.isEmpty) {
      return Future.value(
        const FailureResult<Project>(
          ValidationFailure('Choose at least one skill', field: 'techStack'),
        ),
      );
    }
    if (project.requiredContributors < 1) {
      return Future.value(
        const FailureResult<Project>(
          ValidationFailure(
            'Add at least one required contributor',
            field: 'requiredContributors',
          ),
        ),
      );
    }

    // Editing an existing document is owner-guarded in the data source. A
    // stored project with no owner can never be edited back into a valid
    // state, so reject it here before touching Firestore.
    if (project.id.trim().isNotEmpty && project.ownerId.trim().isEmpty) {
      return Future.value(
        const FailureResult<Project>(
          ValidationFailure(
            'This project has no owner. Re-create it before editing.',
            field: 'ownerId',
          ),
        ),
      );
    }

    final isNew = project.id.trim().isEmpty;
    final upsert = _upsertOverride ?? _remote.upsert;
    final result = await _guard(() => upsert(project));
    if (!isNew) {
      switch (result) {
        case Success(:final data):
          _notifyProjectUpdated(data.id);
        case FailureResult():
          break;
      }
    }
    return result;
  }

  void _notifyProjectUpdated(String projectId) {
    final notify = _notify;
    final id = projectId.trim();
    if (notify == null || id.isEmpty) return;
    unawaited(
      notify.notifyProjectUpdated(projectId: id).onError((_, _) {}),
    );
  }

  @override
  Future<Result<void>> delete(String projectId) {
    if (projectId.trim().isEmpty) {
      return Future.value(
        const FailureResult<void>(
          ValidationFailure('Project id is required'),
        ),
      );
    }
    return _guard(() => _remote.delete(projectId));
  }

  @override
  Future<Result<int>> getJoinedContributions() {
    return _guard(_remote.fetchJoinedContributions);
  }

  @override
  Future<Result<List<ProjectContributor>>> getAcceptedContributors(
    String projectId,
  ) {
    if (projectId.trim().isEmpty) {
      return Future.value(
        const FailureResult<List<ProjectContributor>>(
          ValidationFailure('Project id is required'),
        ),
      );
    }
    return _guard(() => _remote.fetchAcceptedContributors(projectId));
  }

  @override
  Future<Result<void>> recordView(String projectId) {
    return _guard(() => _remote.recordView(projectId));
  }

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Success(await action());
    } on Object catch (error) {
      return FailureResult(mapProjectsError(error));
    }
  }
}
