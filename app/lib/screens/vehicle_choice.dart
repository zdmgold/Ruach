import 'package:ruach/core/catalog/vehicles.dart';
import 'package:ruach/core/logic/vehicle_stats.dart';
import 'package:ruach/core/models/vehicle.dart';
import 'package:ruach/l10n/app_localizations.dart';
import 'package:ruach/l10n/names.dart';
import 'package:ruach/widgets/vehicle_picker.dart';

/// A [VehicleChoice] for [v]: its name, picture and speed, handling and boost pips.
VehicleChoice vehicleChoice(AppLocalizations l, Vehicle v) {
  final VehicleStats s = VehicleStats.of(v, VehicleCatalog.all);
  VehicleStat stat(String label, int pips) =>
      VehicleStat(label: label, pips: pips, spoken: l.statValue(label, pips, VehicleStats.maxPips));
  return VehicleChoice(
    id: v.id,
    label: vehicleName(l, v.kind),
    kind: v.kind,
    stats: <VehicleStat>[
      stat(l.statSpeed, s.speed),
      stat(l.statHandling, s.handling),
      stat(l.statBoost, s.boost),
    ],
  );
}
