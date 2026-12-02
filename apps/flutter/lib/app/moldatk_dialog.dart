import 'package:flutter/material.dart';

import 'moldatk_theme.dart';

class MoldatkDialog extends StatelessWidget {
  const MoldatkDialog({
    required this.title,
    this.content,
    this.actions = const [],
    this.icon = Icons.bolt_outlined,
    super.key,
  });

  final Widget title;
  final Widget? content;
  final List<Widget> actions;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      scrollable: true,
      backgroundColor: theme.colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      constraints: const BoxConstraints(maxWidth: 520),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      titlePadding: EdgeInsets.zero,
      title: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: MoldatkTheme.monthlyGradient),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                color: MoldatkTheme.gold.withValues(alpha: 0.17),
              ),
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: Icon(icon, color: MoldatkTheme.gold, size: 22),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DefaultTextStyle.merge(
                style: (theme.textTheme.titleMedium ?? const TextStyle())
                    .copyWith(color: Colors.white, fontWeight: FontWeight.w900),
                child: title,
              ),
            ),
          ],
        ),
      ),
      contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      content: content,
      actionsPadding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      actions: actions,
    );
  }
}

class MoldatkDialogGroup extends StatelessWidget {
  const MoldatkDialogGroup({
    required this.title,
    required this.icon,
    required this.children,
    super.key,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
        const Divider(height: 1),
        ...children,
      ],
    ),
  );
}

class MoldatkChoiceTile extends StatelessWidget {
  const MoldatkChoiceTile({
    required this.title,
    required this.icon,
    required this.onTap,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: ListTile(
        leading: Icon(icon, color: scheme.primary),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: subtitle == null ? null : Text(subtitle!),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
