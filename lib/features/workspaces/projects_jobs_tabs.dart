import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

class ProjectsJobsTabs extends StatelessWidget {
  const ProjectsJobsTabs({
    super.key,
    required this.jobsSelected,
    required this.onProjects,
    required this.onJobs,
  });

  final bool jobsSelected;
  final VoidCallback onProjects;
  final VoidCallback onJobs;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          _Tab(
            label: 'Projects',
            icon: HugeIcons.strokeRoundedFolder01,
            selected: !jobsSelected,
            onTap: onProjects,
          ),
          _Tab(
            label: 'Field jobs',
            icon: HugeIcons.strokeRoundedTask01,
            selected: jobsSelected,
            onTap: onJobs,
          ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final dynamic icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = selected ? colors.onPrimary : colors.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? colors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          child: InkWell(
            onTap: selected ? null : onTap,
            borderRadius: BorderRadius.circular(7),
            child: SizedBox(
              height: 40,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  HugeIcon(icon: icon, size: 17, color: foreground),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
