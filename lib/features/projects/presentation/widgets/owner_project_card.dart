import 'package:flutter/material.dart';

import '../../../../core/icons/app_icons.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/ds_icon_button.dart';
import '../../domain/entities/project.dart';
import '../../project_layout.dart';
import 'project_avatar.dart';
import 'sparkline_chart.dart';
import 'tech_tag.dart';

class OwnerProjectCard extends StatefulWidget {
  const OwnerProjectCard({
    required this.project,
    required this.weeklyViews,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    super.key,
  });

  final Project project;
  final List<double> weeklyViews;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<OwnerProjectCard> createState() => _OwnerProjectCardState();
}

class _OwnerProjectCardState extends State<OwnerProjectCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final project = widget.project;
    final hasRequests = project.requestsCount > 0;
    final ds = context.ds;
    final textTheme = Theme.of(context).textTheme;
    final tech = project.techStack.take(3).toList(growable: false);

    return Semantics(
      button: true,
      label: 'Open ${project.title}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          transform: Matrix4.translationValues(0, _hovered ? -2 : 0, 0),
          decoration: BoxDecoration(
            color: ds.surface.withValues(alpha: _hovered ? 0.96 : 0.84),
            borderRadius: BorderRadius.circular(ProjectLayout.cardRadius),
            border: Border.all(
              color: _hovered
                  ? AppColors.teal.withValues(alpha: 0.40)
                  : ds.border,
            ),
            boxShadow: _hovered
                ? [
                    BoxShadow(
                      color: AppColors.teal.withValues(alpha: 0.10),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(ProjectLayout.cardRadius),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ProjectAvatar(
                          initials: project.initials,
                          size: 48,
                          highlighted: _hovered,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                project.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.titleLarge?.copyWith(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                project.contributorsLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodySmall?.copyWith(
                                  color: ds.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        DsIconButton(
                          icon: AppIcons.edit,
                          tooltip: 'Edit project',
                          onPressed: widget.onEdit,
                        ),
                        const SizedBox(width: 6),
                        DsIconButton(
                          icon: AppIcons.trash,
                          tooltip: 'Delete project',
                          onPressed: widget.onDelete,
                        ),
                      ],
                    ),
                    if (project.description.trim().isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        project.description.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          color: ds.textMuted,
                          height: 1.45,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                    if (tech.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final tag in tech) TechTag(label: tag),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    SparklineChart(values: widget.weeklyViews),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(
                          AppIcons.eye,
                          size: 14,
                          color: ds.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${project.viewsCount} views',
                          style: textTheme.bodySmall?.copyWith(
                            color: ds.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Views this week',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: ds.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                        if (hasRequests)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.teal,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${project.requestsCount} new '
                              '${project.requestsCount == 1 ? 'request' : 'requests'}',
                              style: textTheme.labelMedium?.copyWith(
                                color: AppColors.onTeal,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0,
                              ),
                            ),
                          )
                        else
                          Text(
                            'No new requests',
                            style: textTheme.bodySmall?.copyWith(
                              color: ds.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          'Open details',
                          style: textTheme.labelMedium?.copyWith(
                            color: AppColors.teal,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          AppIcons.chevronRight,
                          size: 16,
                          color: AppColors.teal.withValues(
                            alpha: _hovered ? 1 : 0.75,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
