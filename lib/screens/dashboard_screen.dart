import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:syncfusion_flutter_gauges/gauges.dart';
import 'dart:async';

import '../models/appliance.dart';
import '../widgets/appliance_card.dart';
import '../services/data_service.dart';
import '../services/ml_service.dart';
import 'manual_entry_screen.dart';
import 'smart_calibration_screen.dart';

class DashboardScreen extends StatefulWidget {
  final double threshold;
  final double unitRate; // ₹ per kWh — from settings

  const DashboardScreen({
    super.key,
    required this.threshold,
    required this.unitRate,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final DataService _dataService = DataService();
  final MLService _mlService = MLService();

  StreamSubscription<DatabaseEvent>? _sensorSub;
  StreamSubscription<DatabaseEvent>? _profilesSub;
  Timer? _offlineTimer;
  Timer? _analysisDebounce;

  // ── Per-second UI refresh timer for running clocks ────────────────────────
  Timer? _clockTimer;

  List<ApplianceProfile> _cachedProfiles = [];
  List<ActiveAppliance> _activeAppliances = [];
  double _unknownWatts = 0.0;

  double _liveWatts = 0.0;
  double _livePF = 1.0;
  double _liveCurrent = 0.0;
  double _liveVoltage = 0.0;
  bool _isOffline = false;

  // ── Active session tracking ───────────────────────────────────────────────
  // Key = device name, Value = DateTime when it was first detected ACTIVE
  // When a device goes INACTIVE, its entry is removed — timer resets
  final Map<String, DateTime> _activeSince = {};

  static const double _noiseBuffer = 3.0;

  @override
  void initState() {
    super.initState();
    _sensorSub = _dataService.liveDataStream.listen(_onSensorTick);
    _profilesSub = _dataService.userProfilesStream.listen(_onProfilesTick);

    _offlineTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) setState(() {});
    });

    // Refresh UI every second so running timers tick visually
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sensorSub?.cancel();
    _profilesSub?.cancel();
    _offlineTimer?.cancel();
    _analysisDebounce?.cancel();
    _clockTimer?.cancel();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SENSOR TICK
  // ─────────────────────────────────────────────────────────────────────────
  void _onSensorTick(DatabaseEvent event) {
    if (event.snapshot.value == null) return;
    final data = Map<dynamic, dynamic>.from(event.snapshot.value as Map);

    final int lastSeen = (data['last_seen'] ?? 0).toInt();
    final int currentEpoch =
        (DateTime.now().millisecondsSinceEpoch ~/ 1000) + 19800;
    final bool isOffline = lastSeen > 0 && (currentEpoch - lastSeen) > 15;

    final double rawWatts = isOffline ? 0.0 : (data['power'] ?? 0.0).toDouble();
    final double rawCurrent = isOffline
        ? 0.0
        : (data['current'] ?? 0.0).toDouble();
    final double rawPF = isOffline ? 0.0 : (data['pf'] ?? 1.0).toDouble();
    final double voltage = isOffline
        ? 0.0
        : (data['voltage'] ?? 0.0).toDouble();

    final double watts = rawWatts < 2.0 ? 0.0 : rawWatts;
    final double current = rawWatts < 2.0 ? 0.0 : rawCurrent;
    final double pf = rawWatts < 2.0 ? 1.0 : rawPF;

    if (mounted) {
      setState(() {
        _liveWatts = watts;
        _livePF = pf;
        _liveCurrent = current;
        _liveVoltage = voltage;
        _isOffline = isOffline;
      });
    }

    // THE ZERO-WATT FIX: If grid goes offline OR drops to 0, instantly bypass the AI
    // and wipe all active devices off the screen so they don't get "stuck".
    if (isOffline || watts == 0.0) {
      _activeSince.clear();
      if (mounted) {
        setState(() {
          _activeAppliances = [];
          _unknownWatts = 0.0;
        });
      }
      return;
    }

    _analysisDebounce?.cancel();
    _analysisDebounce = Timer(const Duration(milliseconds: 800), () async {
      if (!mounted) return;

      final List<ActiveAppliance> activeDevices = await compute(
        MLService.analyzePowerIsolate,
        {'watts': watts, 'pf': pf, 'profiles': _cachedProfiles},
      );

      final List<ActiveAppliance> knownDevices = activeDevices
          .where((d) => d.name != 'Unknown Load')
          .toList();

      final double unknownWatts = activeDevices
          .where((d) => d.name == 'Unknown Load')
          .fold(0.0, (sum, d) => sum + d.power);

      // ── Update _activeSince map ─────────────────────────────────────────
      final Set<String> nowActiveNames = knownDevices
          .map((d) => d.name)
          .toSet();

      // Add newly active devices
      for (final device in knownDevices) {
        if (!_activeSince.containsKey(device.name)) {
          _activeSince[device.name] = DateTime.now();
        }
      }

      // Remove devices that are no longer active
      _activeSince.removeWhere((name, _) => !nowActiveNames.contains(name));

      if (mounted) {
        setState(() {
          _activeAppliances = knownDevices;
          _unknownWatts = unknownWatts;
        });
      }
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // PROFILES TICK
  // ─────────────────────────────────────────────────────────────────────────
  void _onProfilesTick(DatabaseEvent event) {
    if (event.snapshot.value == null) {
      if (mounted) setState(() => _cachedProfiles = []);
      return;
    }

    final Map<dynamic, dynamic> raw = Map<dynamic, dynamic>.from(
      event.snapshot.value as Map,
    );

    if (mounted) {
      setState(() {
        _cachedProfiles = raw.entries.map((entry) {
          final val = Map<dynamic, dynamic>.from(entry.value as Map);
          return ApplianceProfile(
            key: entry.key.toString(),
            name: (val['name'] ?? '').toString(),
            watts: (val['watts'] ?? 0.0).toDouble(),
            pf: (val['pf'] ?? 1.0).toDouble(),
          );
        }).toList();
      });
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  String _formatDuration(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String _formatCost(double watts, Duration elapsed) {
    final double hours = elapsed.inSeconds / 3600.0;
    final double cost = (watts / 1000.0) * hours * widget.unitRate;
    return '₹${cost.toStringAsFixed(2)}';
  }

  IconData _getIconForAppliance(String name) {
    final n = name.toLowerCase();
    if (n.contains('mobile')) return FontAwesomeIcons.mobileScreenButton;
    if (n.contains('laptop')) return FontAwesomeIcons.laptop;
    if (n.contains('bulb') || n.contains('light') || n.contains('tube'))
      return FontAwesomeIcons.lightbulb;
    if (n.contains('tv') || n.contains('television'))
      return FontAwesomeIcons.tv;
    if (n.contains('fan')) return FontAwesomeIcons.fan;
    if (n.contains('pc') || n.contains('computer'))
      return FontAwesomeIcons.desktop;
    if (n.contains('ac') || n.contains('conditioner'))
      return FontAwesomeIcons.snowflake;
    if (n.contains('mixer') || n.contains('grinder'))
      return FontAwesomeIcons.blender;
    if (n.contains('cooler')) return FontAwesomeIcons.wind;
    return FontAwesomeIcons.plug;
  }

  void _showAddApplianceModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(25.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "ADD NEW APPLIANCE",
              style: GoogleFonts.orbitron(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            ListTile(
              leading: const Icon(Icons.edit_note, color: Colors.white),
              title: Text(
                "Manual Entry",
                style: GoogleFonts.rajdhani(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: const Text(
                "Enter Watts and Power Factor manually.",
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ManualEntryScreen()),
                );
              },
            ),
            const Divider(color: Colors.white10),
            ListTile(
              leading: const Icon(Icons.memory, color: Color(0xFF00E676)),
              title: Text(
                "Smart Calibration",
                style: GoogleFonts.rajdhani(
                  color: const Color(0xFF00E676),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: const Text(
                "AI will automatically profile the device signature.",
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SmartCalibrationScreen(),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final bool isNearLimit = _liveWatts > (widget.threshold * 0.8);

    final Map<String, ActiveAppliance> activeMap = {
      for (final a in _activeAppliances) a.name: a,
    };

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: Text(
          "VOLT-GUARD AI",
          style: GoogleFonts.orbitron(letterSpacing: 2, fontSize: 16),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddApplianceModal,
        backgroundColor: const Color(0xFF00E676),
        icon: const Icon(Icons.add, color: Colors.black),
        label: Text(
          "ADD APPLIANCE",
          style: GoogleFonts.rajdhani(
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: 100,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLiveHeader(
              _liveWatts,
              _livePF,
              _liveCurrent,
              _liveVoltage,
              widget.threshold,
            ),

            if (isNearLimit) _buildWarning(),
            const SizedBox(height: 15),

            Text(
              "APPLIANCES",
              style: GoogleFonts.rajdhani(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: const Color.fromARGB(255, 219, 219, 219),
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 10),

            if (_unknownWatts > _noiseBuffer)
              _buildUnknownLoadCard(_unknownWatts),

            if (_cachedProfiles.isEmpty && _unknownWatts <= _noiseBuffer)
              Container(
                padding: const EdgeInsets.all(20),
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: Colors.white24),
                ),
                child: Center(
                  child: Text(
                    "No appliances configured.\nTap the + button to calibrate your first device.",
                    textAlign: TextAlign.center,
                    style: GoogleFonts.rajdhani(color: Colors.white54),
                  ),
                ),
              )
            else
              Column(
                children: _cachedProfiles.map((profile) {
                  final ActiveAppliance? active = activeMap[profile.name];
                  final bool isActive = active != null;
                  final double power = active?.power ?? 0.0;

                  final DateTime? since = _activeSince[profile.name];
                  final Duration elapsed = since != null
                      ? DateTime.now().difference(since)
                      : Duration.zero;

                  return Dismissible(
                    key: Key(profile.key),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withOpacity(0.8),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 25),
                      child: const Icon(
                        Icons.delete_forever,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                    onDismissed: (direction) {
                      _activeSince.remove(profile.name);
                      _dataService.deleteAppliance(profile.key);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: Colors.redAccent,
                          content: Text(
                            "${profile.name} removed from AI Core.",
                            style: GoogleFonts.rajdhani(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      );
                    },
                    child: _buildApplianceCard(
                      profile.name,
                      power,
                      isActive,
                      elapsed,
                    ),
                  );
                }).toList(),
              ),

            const SizedBox(height: 25),
            _buildAITrainingButton(),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // APPLIANCE CARD — UI Polished
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildApplianceCard(
    String name,
    double power,
    bool isActive,
    Duration elapsed,
  ) {
    final Color borderColor = isActive
        ? const Color(0xFF00E676)
        : Colors.transparent;

    return Container(
      // FIX: Increased bottom margin from 10 to 18 to give cards more breathing room
      margin: const EdgeInsets.only(bottom: 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: isActive ? 1.5 : 0),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: const Color(0xFF00E676).withOpacity(0.15),
                  blurRadius: 15,
                  spreadRadius: -5,
                ),
              ]
            : [],
      ),
      child: Stack(
        children: [
          ApplianceCard(
            appliance: Appliance(
              name: name,
              // FIX: Added \n\n when active. This invisibly inflates the ApplianceCard
              // height so the timer row below sits in clean empty space without overlapping!
              power: isActive
                  ? "${power.toStringAsFixed(1)}W\n\n"
                  : "0.0W\nOffline",
              icon: _getIconForAppliance(name),
              color: isActive
                  ? const Color(0xFF00E676)
                  : Colors.grey.withOpacity(0.5),
            ),
          ),

          // ── ACTIVE badge (top right) ────────────────────────────────
          if (isActive)
            Positioned(
              top: 15,
              right: 20,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF00E676).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF00E676).withOpacity(0.5),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Color(0xFF00E676),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      "ACTIVE",
                      style: GoogleFonts.rajdhani(
                        color: const Color(0xFF00E676),
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ── Running time + cost bar (bottom of card) ───────────────
          if (isActive)
            Positioned(
              bottom:
                  16, // FIX: Lifted from 12 to 16 for better internal padding
              left: 16,
              right: 16,
              child: Row(
                children: [
                  Icon(Icons.timer_outlined, size: 14, color: Colors.white38),
                  const SizedBox(width: 4),
                  Text(
                    _formatDuration(elapsed),
                    style: GoogleFonts.rajdhani(
                      fontSize: 14, // FIX: Increased by 1
                      color: Colors.white54,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(Icons.currency_rupee, size: 14, color: Colors.white38),
                  const SizedBox(width: 2),
                  Text(
                    _formatCost(power, elapsed),
                    style: GoogleFonts.rajdhani(
                      fontSize: 12, // FIX: Increased by 1
                      color: Colors.white54,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    "${(power / 1000.0).toStringAsFixed(3)} kWh/hr",
                    style: GoogleFonts.rajdhani(
                      fontSize: 12, // FIX: Increased by 1
                      color: Colors.white38,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildUnknownLoadCard(double power) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.orangeAccent, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.orangeAccent.withOpacity(0.15),
            blurRadius: 15,
            spreadRadius: -5,
          ),
        ],
      ),
      child: ApplianceCard(
        appliance: Appliance(
          name: "Unknown Load",
          power: "${power.toStringAsFixed(1)}W\nUncalibrated Device Detected",
          icon: Icons.help_outline,
          color: Colors.orangeAccent,
        ),
      ),
    );
  }

  Widget _buildLiveHeader(
    double watts,
    double pf,
    double current,
    double voltage,
    double maxThreshold,
  ) {
    final double healthScore =
        (1.0 - (watts / maxThreshold)).clamp(0.0, 1.0) * 100;
    final Color healthColor = healthScore > 20
        ? const Color(0xFF00E676)
        : Colors.redAccent;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.bolt, color: healthColor, size: 14),
              const SizedBox(width: 8),
              Text(
                "SYSTEM HEALTH: ${healthScore.toStringAsFixed(0)}%",
                style: GoogleFonts.rajdhani(
                  letterSpacing: 1.5,
                  fontSize: 11,
                  color: healthColor.withOpacity(0.7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 200,
            child: SfRadialGauge(
              axes: <RadialAxis>[
                RadialAxis(
                  minimum: 0,
                  maximum: maxThreshold,
                  showLabels: false,
                  showTicks: false,
                  axisLineStyle: const AxisLineStyle(
                    thickness: 0.1,
                    color: Colors.white10,
                    thicknessUnit: GaugeSizeUnit.factor,
                  ),
                  pointers: <GaugePointer>[
                    RangePointer(
                      value: watts,
                      width: 0.1,
                      sizeUnit: GaugeSizeUnit.factor,
                      color: healthColor,
                      cornerStyle: CornerStyle.bothCurve,
                    ),
                  ],
                  annotations: <GaugeAnnotation>[
                    GaugeAnnotation(
                      widget: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            watts.toStringAsFixed(1),
                            style: GoogleFonts.rajdhani(
                              fontSize: 55,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            "WATTS (W)",
                            style: GoogleFonts.rajdhani(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF00E676),
                              letterSpacing: 1.2,
                            ),
                          ),
                          Text(
                            "CURRENT LOAD",
                            style: GoogleFonts.rajdhani(
                              fontSize: 11,
                              color: Colors.white54,
                              letterSpacing: 2.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(color: Colors.white10),
          const SizedBox(height: 15),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _statItem(pf.toStringAsFixed(2), "Power Factor"),
              _statItem("${current.toStringAsFixed(2)}A", "Current"),
              _statItem("${voltage.toStringAsFixed(1)}V", "Voltage"),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statItem(String val, String label) {
    return Column(
      children: [
        Text(
          val,
          style: GoogleFonts.rajdhani(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: Colors.white54),
        ),
      ],
    );
  }

  Widget _buildWarning() {
    return Container(
      margin: const EdgeInsets.only(top: 15),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.redAccent.withOpacity(0.1),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.redAccent.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: Colors.redAccent,
            size: 18,
          ),
          const SizedBox(width: 10),
          Text(
            "CRITICAL LOAD: High Usage Alert",
            style: GoogleFonts.rajdhani(
              color: Colors.redAccent,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAITrainingButton() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        children: [
          const Icon(Icons.psychology, color: Color(0xFF00E676)),
          const SizedBox(width: 15),
          Expanded(
            child: Text(
              "VoltGuard Dynamic AI Core Active. Listening to custom user profiles.",
              style: GoogleFonts.rajdhani(color: Colors.white70, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
