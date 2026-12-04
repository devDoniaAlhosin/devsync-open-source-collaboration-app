/// Time window for the GitHub analytics section.
enum InsightsPeriod {
  days7('7 days', 'Last 7 days'),
  days30('30 days', 'Last 30 days'),
  days90('90 days', 'Last 90 days');

  const InsightsPeriod(this.chipLabel, this.longLabel);

  final String chipLabel;
  final String longLabel;
}

class BarPoint {
  const BarPoint(this.label, this.value);

  final String label;
  final int value;
}

class PeriodStats {
  const PeriodStats({
    required this.prsMerged,
    required this.commits,
    required this.reviews,
    required this.activeProjects,
    required this.bars,
  });

  final int prsMerged;
  final int commits;
  final int reviews;
  final int activeProjects;
  final List<BarPoint> bars;
}

class Milestone {
  const Milestone({
    required this.title,
    required this.subtitle,
    required this.achieved,
    required this.number,
  });

  final String title;
  final String subtitle;
  final bool achieved;
  final int number;
}

/// In-app collaboration activity (not GitHub).
class DevSyncActivity {
  const DevSyncActivity({
    required this.requestsSent,
    required this.requestsReceived,
    required this.requestsAccepted,
    required this.requestsPending,
    required this.projectsOwned,
    required this.connections,
  });

  const DevSyncActivity.empty()
    : requestsSent = 0,
      requestsReceived = 0,
      requestsAccepted = 0,
      requestsPending = 0,
      projectsOwned = 0,
      connections = 0;

  /// Join requests you sent.
  final int requestsSent;

  /// Join requests others sent to your projects.
  final int requestsReceived;

  /// Accepted collaborations (sent or received).
  final int requestsAccepted;

  /// Still waiting (sent or received).
  final int requestsPending;

  /// Projects you published.
  final int projectsOwned;

  /// Distinct projects with an accepted request involving you.
  final int connections;
}

class InsightsData {
  const InsightsData({
    required this.app,
    required this.hasGithub,
    required this.summaryPrs,
    required this.summaryCommits,
    required this.summaryProjects,
    required this.stats,
    required this.milestones,
  });

  final DevSyncActivity app;
  final bool hasGithub;
  final int summaryPrs;
  final int summaryCommits;
  final int summaryProjects;
  final Map<InsightsPeriod, PeriodStats> stats;
  final List<Milestone> milestones;

  PeriodStats statsFor(InsightsPeriod p) =>
      stats[p] ??
      const PeriodStats(
        prsMerged: 0,
        commits: 0,
        reviews: 0,
        activeProjects: 0,
        bars: [],
      );

  factory InsightsData.sample() {
    const week = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final week7 = [
      for (final (i, v) in [3, 7, 4, 10, 6, 13, 8].indexed)
        BarPoint(week[i], v),
    ];
    final weeks4 = [
      for (final (i, v) in [38, 52, 44, 56].indexed) BarPoint('W${i + 1}', v),
    ];
    final weeks12 = [
      for (final (i, v) in [
        30,
        42,
        35,
        50,
        44,
        61,
        48,
        55,
        40,
        63,
        52,
        70,
      ].indexed)
        BarPoint('W${i + 1}', v),
    ];

    return InsightsData(
      app: const DevSyncActivity(
        requestsSent: 5,
        requestsReceived: 3,
        requestsAccepted: 4,
        requestsPending: 2,
        projectsOwned: 2,
        connections: 4,
      ),
      hasGithub: true,
      summaryPrs: 12,
      summaryCommits: 48,
      summaryProjects: 4,
      stats: {
        InsightsPeriod.days7: PeriodStats(
          prsMerged: 12,
          commits: 48,
          reviews: 7,
          activeProjects: 4,
          bars: week7,
        ),
        InsightsPeriod.days30: PeriodStats(
          prsMerged: 41,
          commits: 190,
          reviews: 26,
          activeProjects: 6,
          bars: weeks4,
        ),
        InsightsPeriod.days90: PeriodStats(
          prsMerged: 118,
          commits: 540,
          reviews: 71,
          activeProjects: 9,
          bars: weeks12,
        ),
      },
      milestones: const [
        Milestone(
          title: 'First collaboration request',
          subtitle: 'You reached out to a project',
          achieved: true,
          number: 1,
        ),
        Milestone(
          title: 'Connected collaborator',
          subtitle: 'An accepted join on either side',
          achieved: true,
          number: 2,
        ),
        Milestone(
          title: 'Project publisher',
          subtitle: 'You listed a project on DevSync',
          achieved: true,
          number: 3,
        ),
      ],
    );
  }
}
