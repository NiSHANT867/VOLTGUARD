import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_database/firebase_database.dart';
import '../services/data_service.dart';

class HistoryScreen extends StatelessWidget {
  final double threshold;
  final double weeklyBudget;
  final double unitRate;
  final DataService _dataService = DataService();

  HistoryScreen({
    super.key,
    required this.threshold,
    required this.weeklyBudget,
    required this.unitRate,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          "TRENDS & ANALYSIS",
          style: GoogleFonts.orbitron(letterSpacing: 2, fontSize: 14),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
      ),
      body: StreamBuilder<DatabaseEvent>(
        stream: _dataService.liveDataStream,
        builder: (context, snapshot) {
          // Loading State
          if (!snapshot.hasData || snapshot.data!.snapshot.value == null) {
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFF00E676)),
            );
          }

          // Fetch Live Data from Firebase
          final Map<dynamic, dynamic> data = Map<dynamic, dynamic>.from(
            snapshot.data!.snapshot.value as Map,
          );

          // LIVE VALUES: Actual cumulative units from ESP8266
          double actualUnits = (data['total_kwh'] ?? 0.0).toDouble();
          double currentBill = actualUnits * unitRate;

          // EXTRACT HISTORY FOLDER FOR THE CHART
          final Map<dynamic, dynamic> history = data['history'] != null
              ? Map<dynamic, dynamic>.from(data['history'] as Map)
              : {};

          // Helper to get daily value or return 0.0 if not yet recorded
          double getDayVal(String day) => (history[day] ?? 0.0).toDouble();

          // BILL PROJECTION LOGIC
          int dayOfMonth = DateTime.now().day;
          double avgDailyKwh = actualUnits / (dayOfMonth > 0 ? dayOfMonth : 1);
          double predictedUnits = avgDailyKwh * 30;
          double projectedTotalBill = predictedUnits * unitRate;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. MONTH-TO-DATE STATUS (Live)
                _buildSectionHeader("MONTH-TO-DATE STATUS"),
                const SizedBox(height: 15),
                _buildMonthlyActualsCard(actualUnits, currentBill),

                const SizedBox(height: 30),

                // 2. MONTHLY PROJECTION (Live)
                _buildSectionHeader("MONTHLY PROJECTION"),
                const SizedBox(height: 15),
                _buildBillPredictionCard(projectedTotalBill, predictedUnits),

                const SizedBox(height: 40),

                // 3. WEEKLY CONSUMPTION
                Text(
                  "WEEKLY CONSUMPTION (kWh)",
                  style: GoogleFonts.rajdhani(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 25),

                // Pass the helper function to build the chart with real values
                _buildHistoryBarChart(getDayVal),

                const SizedBox(height: 25),
                _buildPredictionInsight(actualUnits),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: GoogleFonts.rajdhani(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: Colors.white,
        letterSpacing: 2,
      ),
    );
  }

  Widget _buildMonthlyActualsCard(double units, double bill) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Row(
        children: [
          _actualItem("TOTAL UNITS", "${units.toStringAsFixed(1)} kWh"),
          Container(width: 1, height: 40, color: Colors.white24),
          _actualItem("CURRENT BILL", "₹${bill.toStringAsFixed(2)}"),
        ],
      ),
    );
  }

  Widget _actualItem(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 10),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: GoogleFonts.rajdhani(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBillPredictionCard(double totalBill, double units) {
    return Container(
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: const Color(0xFF00E676).withOpacity(0.2)),
      ),
      child: Column(
        children: [
          const Text(
            "ESTIMATED BILL (END OF MONTH)",
            style: TextStyle(
              color: Colors.white70,
              letterSpacing: 1.5,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            "₹${totalBill.toStringAsFixed(2)}",
            style: GoogleFonts.rajdhani(
              fontSize: 45,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF00E676),
            ),
          ),
          const SizedBox(height: 15),
          LinearProgressIndicator(
            value: (units / (weeklyBudget * 4.3)).clamp(0.0, 1.0),
            backgroundColor: Colors.white10,
            color: const Color(0xFF00E676),
            minHeight: 6,
          ),
        ],
      ),
    );
  }

  // UPDATED: Now accepts a function to get real day values
  Widget _buildHistoryBarChart(double Function(String) getVal) {
    return SizedBox(
      height: 220,
      child: BarChart(
        BarChartData(
          extraLinesData: ExtraLinesData(
            horizontalLines: [
              HorizontalLine(
                y: weeklyBudget,
                color: const Color(0xFF00E676).withOpacity(0.3),
                strokeWidth: 1.5,
                dashArray: [5, 5],
                label: HorizontalLineLabel(
                  show: true,
                  alignment: Alignment.topRight,
                  style: GoogleFonts.rajdhani(
                    color: const Color(0xFF00E676),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                  labelResolver: (line) => 'TARGET: ${weeklyBudget.toInt()}kWh',
                ),
              ),
            ],
          ),
          borderData: FlBorderData(show: false),
          gridData: const FlGridData(show: false),
          titlesData: FlTitlesData(
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) {
                  const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
                  if (value.toInt() >= 0 && value.toInt() < days.length) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        days[value.toInt()],
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 10,
                        ),
                      ),
                    );
                  }
                  return const SizedBox();
                },
              ),
            ),
            leftTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
          ),
          barGroups: [
            // CONNECTING TO REAL DAY KEYS IN FIREBASE
            _makeBar(0, getVal("Mon")),
            _makeBar(1, getVal("Tue")),
            _makeBar(2, getVal("Wed")),
            _makeBar(3, getVal("Thu")),
            _makeBar(4, getVal("Fri")),
            _makeBar(5, getVal("Sat")),
            _makeBar(6, getVal("Sun")),
          ],
        ),
      ),
    );
  }

  BarChartGroupData _makeBar(int x, double y) {
    return BarChartGroupData(
      x: x,
      barRods: [
        BarChartRodData(
          toY: y,
          color: y > (weeklyBudget / 7)
              ? Colors.redAccent
              : const Color(0xFF00E676),
          width: 18,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
          backDrawRodData: BackgroundBarChartRodData(
            show: true,
            toY: weeklyBudget,
            color: Colors.white.withOpacity(0.02),
          ),
        ),
      ],
    );
  }

  Widget _buildPredictionInsight(double currentUnits) {
    bool isExceeding = currentUnits > weeklyBudget;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        children: [
          Icon(
            Icons.trending_up,
            color: isExceeding ? Colors.orangeAccent : const Color(0xFF00E676),
            size: 20,
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Text(
              isExceeding
                  ? "Alert: Based on your ${weeklyBudget.toInt()}kWh limit, you are over-consuming this week."
                  : "Great! You are currently within your ${weeklyBudget.toInt()}kWh energy budget.",
              style: GoogleFonts.rajdhani(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
