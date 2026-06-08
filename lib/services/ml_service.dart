import 'package:flutter/foundation.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

class ApplianceProfile {
  final String key;
  final String name;
  final double watts;
  final double pf;

  ApplianceProfile({
    required this.key,
    required this.name,
    required this.watts,
    required this.pf,
  });
}

class ActiveAppliance {
  final String name;
  final double power;

  ActiveAppliance({required this.name, required this.power});
}

class PowerReading {
  final double watts;
  final double pf;
  final DateTime timestamp;

  PowerReading({
    required this.watts,
    required this.pf,
    required this.timestamp,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// ML SERVICE
//
// APPROACH: Pure snapshot combinatorial analysis on every tick.
//
// Every tick:
//   1. Take live watts
//   2. Find best combination of calibrated devices that fits inside live watts
//   3. Show matched devices as ACTIVE at exact calibrated watts
//   4. Show remainder as Unknown Load
//   5. If no profiles → 100% Unknown Load
//
// EXAMPLES:
//   Live=200W, profiles=[]
//   → Unknown Load: 200W
//
//   Live=200W, profiles=[Fan=45W, TV=80W]
//   → Fan ACTIVE, TV ACTIVE, Unknown Load: 75W
//
//   Live=50W, profiles=[Fan=45W, TV=80W]
//   → TV doesn't fit (80>53). Fan fits.
//   → Fan ACTIVE, Unknown Load: 5W
//
//   Live=11W, profiles=[Charger=11W, Fan=45W]
//   → Fan doesn't fit. Charger fits perfectly.
//   → Charger ACTIVE, no Unknown Load
// ─────────────────────────────────────────────────────────────────────────────
class MLService {
  // ── Tuning ────────────────────────────────────────────────────────────────
  static const double _noiseBuffer = 3.0; // W — hardware sensor tolerance
  static const double _deadGrid = 2.0; // W — below this = nothing on
  static const double _perfectMatch = 1.0; // W — stop searching, good enough
  static const int _maxComboDepth = 10; // max simultaneous devices

  // ─────────────────────────────────────────────────────────────────────────
  // CORE ANALYSIS — called on every sensor tick via compute()
  // ─────────────────────────────────────────────────────────────────────────
  List<ActiveAppliance> analyzePower(
    double liveWatts,
    double livePF,
    List<ApplianceProfile> profiles,
  ) {
    // 1. Dead grid
    if (liveWatts < _deadGrid) return [];

    // 2. No calibrated devices — everything unknown
    if (profiles.isEmpty) {
      return [ActiveAppliance(name: 'Unknown Load', power: liveWatts)];
    }

    // 3. Sort largest first — finds good solutions early, prunes faster
    final List<ApplianceProfile> sorted = [...profiles]
      ..sort((a, b) => b.watts.compareTo(a.watts));

    // 4. Filter out devices that can never fit
    final List<ApplianceProfile> candidates = sorted
        .where((p) => p.watts <= liveWatts + _noiseBuffer)
        .toList();

    // 5. No device fits at all — everything unknown
    if (candidates.isEmpty) {
      return [ActiveAppliance(name: 'Unknown Load', power: liveWatts)];
    }

    // ── DFS Combinatorial Search ──────────────────────────────────────────
    double bestResidual = liveWatts;
    List<ApplianceProfile> bestCombo = [];

    void dfs(
      int startIndex,
      double usedWatts,
      List<ApplianceProfile> currentCombo,
    ) {
      final double residual = liveWatts - usedWatts;

      // Save if this combo explains more power than current best
      if (residual < bestResidual) {
        bestResidual = residual;
        bestCombo = List.from(currentCombo);
      }

      // Perfect match — stop searching
      if (bestResidual <= _perfectMatch) return;

      // Depth cap
      if (currentCombo.length >= _maxComboDepth) return;

      for (int i = startIndex; i < candidates.length; i++) {
        final double newUsed = usedWatts + candidates[i].watts;

        // Strict boundary — device only fits within noise buffer
        if (newUsed > liveWatts + _noiseBuffer) continue;

        currentCombo.add(candidates[i]);
        dfs(i + 1, newUsed, currentCombo); // i+1 = each device used once
        currentCombo.removeLast();
      }
    }

    dfs(0, 0.0, []);

    // ── Build Output ──────────────────────────────────────────────────────
    final List<ActiveAppliance> result = [];

    // Matched devices at exact calibrated watts — never stretched
    for (final profile in bestCombo) {
      result.add(ActiveAppliance(name: profile.name, power: profile.watts));
    }

    // Remainder → Unknown Load (only if above noise floor)
    if (bestResidual > _noiseBuffer) {
      result.insert(
        0,
        ActiveAppliance(name: 'Unknown Load', power: bestResidual),
      );
    }

    return result;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // STATIC ISOLATE ENTRY POINT
  // Required by Flutter's compute() — must be static
  // Runs the DFS on a background thread so UI never freezes
  // ─────────────────────────────────────────────────────────────────────────
  static List<ActiveAppliance> analyzePowerIsolate(Map<String, dynamic> args) {
    final double watts = args['watts'] as double;
    final double pf = args['pf'] as double;
    final List<ApplianceProfile> profiles = (args['profiles'] as List)
        .cast<ApplianceProfile>();
    return MLService().analyzePower(watts, pf, profiles);
  }
}
