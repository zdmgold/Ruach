import 'package:flutter/widgets.dart';
import 'package:ruach/core/models/vehicle.dart';
import 'package:ruach/theme/app_icon.dart';
import 'package:ruach/theme/app_theme.dart';
import 'package:ruach/theme/icons.dart';
import 'package:ruach/theme/tokens.dart';
import 'package:ruach/widgets/pressable.dart';

/// One stat of a vehicle, as pips out of [VehicleStat.maxPips].
final class VehicleStat {
  const VehicleStat({required this.label, required this.pips, required this.spoken});

  static const int maxPips = 5;

  final String label;
  final int pips;

  /// Read out by a screen reader, for example "Speed: 4 of 5".
  final String spoken;
}

/// One choice in a [VehiclePicker].
final class VehicleChoice {
  const VehicleChoice({
    required this.id,
    required this.label,
    required this.kind,
    this.stats = const <VehicleStat>[],
  });

  final String id;
  final String label;
  final VehicleKind kind;
  final List<VehicleStat> stats;

  /// The rendered picture of this vehicle, named after its kind.
  String get preview => 'assets/previews/${kind.name}.png'; // l10n-ok
}

/// The player's vehicles as a row of cards, each with a picture of the vehicle;
/// the chosen card carries a check and a border, and its speed, handling and
/// boost show underneath as pips.
class VehiclePicker extends StatelessWidget {
  const VehiclePicker({
    required this.choices,
    required this.selectedId,
    required this.onSelected,
    super.key,
  });

  static const double cardWidth = 148;
  static const double pictureHeight = 84;

  final List<VehicleChoice> choices;
  final String selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final VehicleChoice? chosen = choices.where((VehicleChoice c) => c.id == selectedId).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          height: pictureHeight + 64,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.zero,
            itemCount: choices.length,
            separatorBuilder: (BuildContext context, int i) => const SizedBox(width: AppSpacing.s8),
            itemBuilder: (BuildContext context, int i) => _card(theme, choices[i]),
          ),
        ),
        if (chosen != null && chosen.stats.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.s12),
          for (final VehicleStat s in chosen.stats) _bar(theme, s),
        ],
      ],
    );
  }

  Widget _card(AppThemeData theme, VehicleChoice c) {
    final bool on = c.id == selectedId;
    return Pressable(
      onTap: () => onSelected(c.id),
      semanticLabel: c.label,
      builder: (BuildContext context, bool pressed) => DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colors.bgTertiary,
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(
            color: on ? theme.colors.accent : const Color(0x00000000),
            width: 2,
          ),
        ),
        child: SizedBox(
          width: cardWidth,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  height: pictureHeight,
                  child: Image.asset(
                    c.preview,
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                    errorBuilder: (BuildContext context, Object e, StackTrace? s) => const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(height: AppSpacing.s4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    if (on) ...<Widget>[
                      AppIcon(AppIcons.check, size: AppIconSizes.rowTrailing, color: theme.colors.accent),
                      const SizedBox(width: AppSpacing.s4),
                    ],
                    Flexible(
                      child: Text(
                        c.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.type.footnote.copyWith(color: theme.colors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar(AppThemeData theme, VehicleStat s) {
    return Semantics(
      label: s.spoken,
      container: true,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 96,
              child: Text(s.label, style: theme.type.footnote.copyWith(color: theme.colors.textSecondary)),
            ),
            for (int i = 0; i < VehicleStat.maxPips; i++) ...<Widget>[
              SizedBox(
                width: 28,
                height: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: i < s.pips ? theme.colors.accent : theme.colors.border,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s4),
            ],
          ],
        ),
      ),
    );
  }
}
