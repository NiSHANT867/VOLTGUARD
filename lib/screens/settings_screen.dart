import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_database/firebase_database.dart';
import '../services/data_service.dart';

class SettingsScreen extends StatelessWidget {
  final double threshold;
  final double weeklyBudget;
  final double unitRate;
  final Function(double, double, double) onSettingsChanged;

  // DataService to check live connection status
  final DataService _dataService = DataService();

  SettingsScreen({
    super.key,
    required this.threshold,
    required this.weeklyBudget,
    required this.unitRate,
    required this.onSettingsChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          "SYSTEM CONFIG",
          style: GoogleFonts.orbitron(letterSpacing: 2, fontSize: 14),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader("HARDWARE STATUS"),

            // --- FIXED DYNAMIC HEARTBEAT STATUS CHECK (IST MATCH) ---
            StreamBuilder<DatabaseEvent>(
              stream: _dataService.liveDataStream,
              builder: (context, snapshot) {
                bool isOnline = false;

                if (snapshot.hasData && snapshot.data!.snapshot.value != null) {
                  final data = Map<dynamic, dynamic>.from(
                    snapshot.data!.snapshot.value as Map,
                  );

                  // 1. Get the timestamp from ESP8266 (This is in IST)
                  int lastSeen = data['last_seen'] ?? 0;

                  // 2. Get current phone time in UTC (seconds)
                  int currentUtcTime =
                      DateTime.now().millisecondsSinceEpoch ~/ 1000;

                  // 3. Convert phone time to IST by adding 19,800 seconds (5.5 hours)
                  int currentTimeIST = currentUtcTime + 19800;

                  // 4. Compare the two IST times (with a 20-second network buffer)
                  isOnline = (currentTimeIST - lastSeen).abs() < 20;
                }

                return _buildStatusCard(isOnline);
              },
            ),

            const SizedBox(height: 30),
            _buildSectionHeader("SYSTEM PARAMETERS"),
            _buildInputPanel(),
            const SizedBox(height: 30),
            _buildSectionHeader("FIRMWARE INFO"),
            const Text(
              "VoltGuard AI Core v1.0.4\nBuild Optimized for ESP8266/PZEM-004T",
              style: TextStyle(
                color: Colors.white70,
                fontSize: 11,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, left: 5),
      child: Text(
        title,
        style: GoogleFonts.rajdhani(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: Colors.white24,
          letterSpacing: 2,
        ),
      ),
    );
  }

  Widget _buildStatusCard(bool isOnline) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Icon(
            Icons.lan,
            color: isOnline ? const Color(0xFF00E676) : Colors.redAccent,
            size: 20,
          ),
          const SizedBox(width: 15),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "ESP8266-NodeMCU",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                isOnline
                    ? "Connected: Cloud Sync Active"
                    : "OFFLINE: Check WiFi/Power",
                style: TextStyle(
                  color: isOnline
                      ? Colors.white54
                      : Colors.redAccent.withOpacity(0.8),
                  fontSize: 10,
                ),
              ),
            ],
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isOnline
                  ? const Color(0xFF00E676).withOpacity(0.1)
                  : Colors.redAccent.withOpacity(0.1),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              isOnline ? "ONLINE" : "OFFLINE",
              style: TextStyle(
                color: isOnline ? const Color(0xFF00E676) : Colors.redAccent,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputPanel() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Column(
        children: [
          _inputRow("Virtual Breaker (Watts)", threshold.toStringAsFixed(0), (
            val,
          ) {
            onSettingsChanged(
              double.tryParse(val) ?? threshold,
              weeklyBudget,
              unitRate,
            );
          }),
          const Divider(color: Colors.white10, height: 30),
          _inputRow(
            "Weekly Energy Target (kWh)",
            weeklyBudget.toStringAsFixed(0),
            (val) {
              onSettingsChanged(
                threshold,
                double.tryParse(val) ?? weeklyBudget,
                unitRate,
              );
            },
          ),
          const Divider(color: Colors.white10, height: 30),
          _inputRow("Unit Price (₹/kWh)", unitRate.toStringAsFixed(2), (val) {
            onSettingsChanged(
              threshold,
              weeklyBudget,
              double.tryParse(val) ?? unitRate,
            );
          }),
        ],
      ),
    );
  }

  Widget _inputRow(String label, String value, Function(String) onSub) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: GoogleFonts.rajdhani(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF00E676),
              ),
            ),
          ],
        ),
        SizedBox(
          width: 70,
          child: TextField(
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            textAlign: TextAlign.right,
            decoration: const InputDecoration(
              hintText: "Edit",
              hintStyle: TextStyle(
                color: Color.fromARGB(167, 255, 255, 255),
                fontSize: 12,
              ),
              border: InputBorder.none,
            ),
            onSubmitted: onSub,
          ),
        ),
      ],
    );
  }
}
