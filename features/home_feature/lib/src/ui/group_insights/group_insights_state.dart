import 'package:home_feature/src/domain/entity/group_insights.dart';
import 'package:home_feature/src/domain/entity/group_insights_period.dart';

enum GroupInsightsStatus { loading, loadFailed, ready, invalidAmounts }

final class GroupInsightsState {
  const GroupInsightsState({required this.period, required this.status, this.summary});

  final GroupInsightsPeriod period;
  final GroupInsightsStatus status;
  final GroupInsights? summary;

  bool get canSelectPeriod {
    if (status == GroupInsightsStatus.ready) return true;

    return status == GroupInsightsStatus.invalidAmounts;
  }
}
