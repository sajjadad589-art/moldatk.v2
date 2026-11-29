import 'package:flutter/material.dart';

class OperationAction {
  const OperationAction({
    required this.label,
    required this.description,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final String description;
  final IconData icon;
  final VoidCallback? onPressed;
}

class OperationSection {
  const OperationSection({required this.title, required this.actions});

  final String title;
  final List<OperationAction> actions;
}

class OperationsHeader extends StatelessWidget {
  const OperationsHeader({
    required this.generator,
    required this.role,
    required this.busy,
    super.key,
  });

  final String generator;
  final String role;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Icon(Icons.bolt, color: scheme.onPrimaryContainer, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    generator,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    role,
                    style: TextStyle(color: scheme.onPrimaryContainer),
                  ),
                  Text(
                    busy ? 'جاري التحقق' : 'بيئة الاختبار',
                    style: TextStyle(color: scheme.onPrimaryContainer),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OperationsDashboard extends StatelessWidget {
  const OperationsDashboard({required this.sections, super.key});

  final List<OperationSection> sections;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final section in sections.where((s) => s.actions.isNotEmpty)) ...[
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(4, 14, 4, 8),
            child: Text(
              section.title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 430 ? 2 : 1;
              final width =
                  (constraints.maxWidth - (columns - 1) * 10) / columns;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final action in section.actions)
                    SizedBox(
                      width: width,
                      child: Card(
                        margin: EdgeInsets.zero,
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          enabled: action.onPressed != null,
                          onTap: action.onPressed,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          leading: Icon(action.icon),
                          title: Text(action.label),
                          subtitle: Text(action.description),
                          trailing: const Icon(Icons.chevron_left),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}
