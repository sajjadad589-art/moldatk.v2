import 'package:flutter/material.dart';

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
    super.key,
  });

  final LegacyOwnerTab selected;
  final VoidCallback? onHome;
  final VoidCallback? onSubscribers;
  final VoidCallback? onAdd;
  final VoidCallback? onSettings;
  final VoidCallback? onGenerator;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final active = dark ? const Color(0xFFF2B544) : const Color(0xFF0B1F3B);
    final inactive = dark ? Colors.white60 : Colors.blueGrey;
    return Material(
      color: dark ? const Color(0xFF0C1427) : Colors.white,
      elevation: 6,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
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
              Expanded(
                child: Center(
                  // In Scaffold's bottom slot, a bare Center expands to the
                  // viewport's height and leaves no space for the page body.
                  heightFactor: 1,
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFF0B1F3B),
                      foregroundColor: const Color(0xFFF2B544),
                      minimumSize: const Size(46, 46),
                    ),
                    onPressed: onAdd,
                    tooltip: 'إضافة مشترك جديد',
                    icon: const Icon(Icons.add),
                  ),
                ),
              ),
              _tab(
                LegacyOwnerTab.settings,
                'الإعدادات',
                Icons.settings_outlined,
                onSettings,
                active,
                inactive,
              ),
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
                Icon(icon, color: color, size: 22),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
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
