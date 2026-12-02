import 'package:flutter/material.dart';

import '../../../app/moldatk_theme.dart';

enum LegacyOwnerTab { home, subscribers, add, settings, generator }

/// Legacy tab order. Null actions remain disabled until their real workflow
/// is available; no placeholder route pretends to manage a generator.
class LegacyOwnerNavigation extends StatelessWidget {
  const LegacyOwnerNavigation({
    required this.selected,
    required this.onHome,
    required this.onSubscribers,
    required this.onAdd,
    required this.onSettings,
    this.onGenerator,
    this.hideUnavailable = false,
    super.key,
  });

  final LegacyOwnerTab selected;
  final VoidCallback? onHome;
  final VoidCallback? onSubscribers;
  final VoidCallback? onAdd;
  final VoidCallback? onSettings;
  final VoidCallback? onGenerator;
  final bool hideUnavailable;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final active = dark ? MoldatkTheme.gold : MoldatkTheme.navy;
    final inactive = dark ? Colors.white70 : const Color(0xFF50677A);
    return Material(
      color: dark ? MoldatkTheme.darkNavigation : Colors.white,
      elevation: 6,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              if (!hideUnavailable || onHome != null)
                _tab(
                  LegacyOwnerTab.home,
                  'الرئيسية',
                  Icons.dashboard_outlined,
                  onHome,
                  active,
                  inactive,
                ),
              _tab(
                LegacyOwnerTab.subscribers,
                'المشتركون',
                Icons.people_outline,
                onSubscribers,
                active,
                inactive,
              ),
              if (!hideUnavailable || onAdd != null)
                Expanded(
                  child: Center(
                    // Do not expand to Scaffold's full available height.
                    heightFactor: 1,
                    child: IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: MoldatkTheme.navy,
                        foregroundColor: MoldatkTheme.gold,
                        minimumSize: const Size(46, 46),
                      ),
                      onPressed: onAdd,
                      tooltip: 'إضافة مشترك جديد',
                      icon: const Icon(Icons.add),
                    ),
                  ),
                ),
              if (!hideUnavailable || onSettings != null)
                _tab(
                  LegacyOwnerTab.settings,
                  'الإعدادات',
                  Icons.settings_outlined,
                  onSettings,
                  active,
                  inactive,
                ),
              if (!hideUnavailable || onGenerator != null)
                _tab(
                  LegacyOwnerTab.generator,
                  'المولد',
                  Icons.power_outlined,
                  onGenerator,
                  active,
                  inactive,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(
    LegacyOwnerTab tab,
    String label,
    IconData icon,
    VoidCallback? action,
    Color active,
    Color inactive,
  ) {
    final isSelected = selected == tab;
    final color = action == null
        ? inactive.withValues(alpha: 0.55)
        : isSelected
        ? active
        : inactive;
    return Expanded(
      child: Semantics(
        selected: isSelected,
        button: true,
        enabled: action != null,
        child: InkWell(
          onTap: action,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 37,
                  height: 27,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? active.withValues(alpha: 0.13)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      color: color,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
