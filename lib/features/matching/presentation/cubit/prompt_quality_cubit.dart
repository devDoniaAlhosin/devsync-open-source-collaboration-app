import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/result/result.dart';
import '../../domain/entities/prompt_quality_metrics.dart';
import '../../domain/usecases/get_prompt_quality_metrics.dart';

enum PromptQualityStatus { initial, loading, loaded, empty, denied, failure }

class PromptQualityState extends Equatable {
  const PromptQualityState({
    this.status = PromptQualityStatus.initial,
    this.metrics,
    this.errorMessage,
  });

  final PromptQualityStatus status;
  final PromptQualityMetrics? metrics;
  final String? errorMessage;

  bool get isLoading => status == PromptQualityStatus.loading;

  @override
  List<Object?> get props => [status, metrics, errorMessage];
}

class PromptQualityCubit extends Cubit<PromptQualityState> {
  PromptQualityCubit({required GetPromptQualityMetrics getMetrics})
    : _getMetrics = getMetrics,
      super(const PromptQualityState());

  final GetPromptQualityMetrics _getMetrics;

  Future<void> load() async {
    if (state.isLoading) return;
    emit(const PromptQualityState(status: PromptQualityStatus.loading));

    final result = await _getMetrics();
    if (isClosed) return;
    switch (result) {
      case Success(:final data):
        emit(
          PromptQualityState(
            status: data.versions.isEmpty
                ? PromptQualityStatus.empty
                : PromptQualityStatus.loaded,
            metrics: data,
          ),
        );
      case FailureResult(:final failure):
        emit(
          PromptQualityState(
            status: failure is PermissionFailure
                ? PromptQualityStatus.denied
                : PromptQualityStatus.failure,
            errorMessage: failure.message,
          ),
        );
    }
  }
}
