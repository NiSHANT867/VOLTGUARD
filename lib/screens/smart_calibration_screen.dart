import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_database/firebase_database.dart';
import 'dart:async';
import '../services/data_service.dart';

enum CalibrationState {
  lockingBaseline,
  waitingForAppliance,
  stabilizing,
  naming,
}

class SmartCalibrationScreen extends StatefulWidget {
  const SmartCalibrationScreen({super.key});

  @override
  State<SmartCalibrationScreen> createState() => _SmartCalibrationScreenState();
}

class _SmartCalibrationScreenState extends State<SmartCalibrationScreen> {
  final DataService _dataService = DataService();
  StreamSubscription<DatabaseEvent>? _streamSub;

  CalibrationState _currentState = CalibrationState.lockingBaseline;

  double _liveWatts = 0.0;
  double _livePF = 1.0; // FIX: default 1.0 not 0.0
  double _lockedBaselineWatts = 0.0;

  double _capturedWatts = 0.0;
  double _capturedPF = 1.0;

  // Raw holders — written synchronously before setState
  // Guarantees freshest value at extraction moment
  double _lastRawWatts = 0.0;
  double _lastRawPF = 1.0;

  int _countdown = 25;
  Timer? _countdownTimer;

  final _nameController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _startListeningToSensor();
  }

  @override
  void dispose() {
    // FIX: resume before cancel to prevent stream leak
    _streamSub?.resume();
    _streamSub?.cancel();
    _countdownTimer?.cancel();
    _nameController.dispose();
    super.dispose();
  }

  void _startListeningToSensor() {
    _streamSub = _dataService.liveDataStream.listen((event) {
      if (event.snapshot.value == null) return;

      final data = Map<dynamic, dynamic>.from(event.snapshot.value as Map);

      final double rawWatts = (data['power'] ?? 0.0).toDouble();
      final double liveWatts = rawWatts < 2.0 ? 0.0 : rawWatts;
      final double livePF = (data['pf'] ?? 1.0).toDouble();

      // FIX: Write raw holders synchronously FIRST — before setState.
      // These are plain fields so they update instantly.
      // Timer reads these at t=0, guaranteed to be the freshest value.
      _lastRawWatts = liveWatts;
      _lastRawPF = livePF;

      if (mounted) {
        setState(() {
          _liveWatts = liveWatts;
          _livePF = livePF;
        });
      }

      // FIX: Spike detection blocked once stabilizing starts.
      // Stream keeps running so _lastRawWatts stays fresh,
      // but no second spike can re-trigger the timer.
      if (_currentState == CalibrationState.waitingForAppliance) {
        if (liveWatts > _lockedBaselineWatts + 3.0) {
          if (mounted) {
            setState(() => _currentState = CalibrationState.stabilizing);
            _startCountdown();
          }
        }
      }
    });
  }

  void _startCountdown() {
    // FIX: Start at 26 internally — first decrement brings it to 25
    // so user always sees 25 first, not 24
    _countdown = 26;
    _countdownTimer?.cancel();

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      final int newCount = _countdown - 1;

      if (newCount > 0) {
        setState(() => _countdown = newCount);
      } else {
        // ── TIMER HIT ZERO ────────────────────────────────────────────
        timer.cancel();

        // FIX: Read from _lastRawWatts — plain sync field,
        // always the freshest sensor value at this exact millisecond.
        // Stream was never paused so this is guaranteed up to date.
        final double rawDelta = _lastRawWatts - _lockedBaselineWatts;
        final double cleanDelta = rawDelta > 0 ? rawDelta : 0.0;
        final double capturedPF = _lastRawPF > 0 ? _lastRawPF : 1.0;

        // NOW pause stream — extraction complete, freeze display
        _streamSub?.pause();

        setState(() {
          _countdown = 0;
          _capturedWatts = cleanDelta;
          _capturedPF = capturedPF;
          _currentState = CalibrationState.naming;
        });
      }
    });
  }

  void _saveToDatabase() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    try {
      await _dataService.saveAppliance(
        _nameController.text.trim(),
        _capturedWatts,
        _capturedPF,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF00E676),
            content: Text(
              "Signature Saved! AI Core Updated.",
              style: GoogleFonts.rajdhani(
                color: Colors.black,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.redAccent,
            content: Text(
              "Save failed. Please try again.",
              style: GoogleFonts.rajdhani(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          "SMART CALIBRATION",
          style: GoogleFonts.orbitron(letterSpacing: 2, fontSize: 16),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(25.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 20),
            _buildLiveMeter(),
            const SizedBox(height: 40),
            _buildCurrentStateUI(),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveMeter() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        shape: BoxShape.circle,
        border: Border.all(
          color: _currentState == CalibrationState.naming
              ? const Color(0xFF00E676)
              : Colors.orangeAccent.withOpacity(0.5),
          width: 2,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _currentState == CalibrationState.naming
                ? _capturedWatts.toStringAsFixed(1)
                : _liveWatts.toStringAsFixed(1),
            style: GoogleFonts.rajdhani(
              fontSize: 48,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          Text(
            _currentState == CalibrationState.naming
                ? "DELTA WATTS"
                : "TOTAL WATTS",
            style: GoogleFonts.rajdhani(
              color: const Color(0xFF00E676),
              letterSpacing: 2,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentStateUI() {
    switch (_currentState) {
      case CalibrationState.lockingBaseline:
        return Column(
          children: [
            const Icon(Icons.waves, size: 60, color: Colors.orangeAccent),
            const SizedBox(height: 20),
            Text(
              "ESTABLISH BASELINE",
              style: GoogleFonts.orbitron(
                fontSize: 22,
                color: Colors.orangeAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 15),
            Text(
              "Keep your current appliances running. Press the button below to lock in the current power grid baseline.",
              textAlign: TextAlign.center,
              style: GoogleFonts.rajdhani(fontSize: 16, color: Colors.white70),
            ),
            const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: () {
                  setState(() {
                    _lockedBaselineWatts = _liveWatts;
                    _currentState = CalibrationState.waitingForAppliance;
                  });
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orangeAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                child: Text(
                  "LOCK BASELINE",
                  style: GoogleFonts.orbitron(
                    color: Colors.black,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                  ),
                ),
              ),
            ),
          ],
        );

      case CalibrationState.waitingForAppliance:
        return Column(
          children: [
            const Icon(
              Icons.electrical_services,
              size: 60,
              color: Color(0xFF00E676),
            ),
            const SizedBox(height: 20),
            Text(
              "BASELINE LOCKED",
              style: GoogleFonts.orbitron(
                fontSize: 22,
                color: const Color(0xFF00E676),
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 15),
            Text(
              "Baseline secured at ${_lockedBaselineWatts.toStringAsFixed(1)}W.\n\nNow plug in and turn ON the new appliance you want to calibrate.",
              textAlign: TextAlign.center,
              style: GoogleFonts.rajdhani(fontSize: 16, color: Colors.white70),
            ),
          ],
        );

      case CalibrationState.stabilizing:
        return Column(
          children: [
            const Icon(Icons.radar, size: 60, color: Colors.cyanAccent),
            const SizedBox(height: 20),
            Text(
              "PROFILING DELTA",
              style: GoogleFonts.orbitron(
                fontSize: 22,
                color: Colors.cyanAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 15),
            Text(
              "Calculating the difference between the baseline and the current load. Bypassing inrush current spike...",
              textAlign: TextAlign.center,
              style: GoogleFonts.rajdhani(fontSize: 16, color: Colors.white70),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Text(
                "$_countdown",
                style: GoogleFonts.orbitron(
                  fontSize: 60,
                  color: Colors.cyanAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );

      case CalibrationState.naming:
        return Form(
          key: _formKey,
          child: Column(
            children: [
              const Icon(
                Icons.check_circle_outline,
                size: 60,
                color: Color(0xFF00E676),
              ),
              const SizedBox(height: 10),
              Text(
                "SIGNATURE EXTRACTED",
                style: GoogleFonts.orbitron(
                  fontSize: 22,
                  color: const Color(0xFF00E676),
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Text(
                      "Extracted Power:\n${_capturedWatts.toStringAsFixed(1)}W",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.rajdhani(
                        color: Colors.white,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      "Locked PF:\n${_capturedPF.toStringAsFixed(2)}",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.rajdhani(
                        color: Colors.white,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              TextFormField(
                controller: _nameController,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: "Appliance Name",
                  labelStyle: const TextStyle(color: Color(0xFF00E676)),
                  hintText: "e.g., Mobile Charger",
                  hintStyle: const TextStyle(color: Colors.white24),
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.05),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(15),
                    borderSide: BorderSide.none,
                  ),
                ),
                validator: (val) =>
                    val == null || val.isEmpty ? "Name is required" : null,
              ),
              const SizedBox(height: 40),
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveToDatabase,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00E676),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  child: _isSaving
                      ? const CircularProgressIndicator(color: Colors.black)
                      : Text(
                          "SAVE CALIBRATION",
                          style: GoogleFonts.orbitron(
                            color: Colors.black,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                          ),
                        ),
                ),
              ),
            ],
          ),
        );
    }
  }
}
