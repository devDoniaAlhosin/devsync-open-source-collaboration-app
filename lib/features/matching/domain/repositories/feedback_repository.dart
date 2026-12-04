import '../../../../core/result/result.dart';
import '../entities/feedback_record.dart';

abstract class FeedbackRepository {
  /// Returns only feedback belonging to the currently authenticated user.
  Future<Result<List<FeedbackRecord>>> getUserFeedback();
}
