import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart'; // ADD THIS
import 'screens/dashboard_screen.dart';
import 'screens/history_screen.dart';
import 'screens/settings_screen.dart';

// --- UPDATED MAIN FUNCTION ---
void main() async {
  // 1. Ensure Flutter framework is ready
  WidgetsFlutterBinding.ensureInitialized();

  // 2. Initialize Firebase and wait for it to finish
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint("Firebase Initialization Error: $e");
  }

  runApp(const VoltGuardPro());
}

class VoltGuardPro extends StatelessWidget {
  const VoltGuardPro({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF050505),
        primaryColor: const Color(0xFF00E676),
      ),
      home: const NavigationWrapper(),
    );
  }
}

class NavigationWrapper extends StatefulWidget {
  const NavigationWrapper({super.key});
  @override
  State<NavigationWrapper> createState() => _NavigationWrapperState();
}

class _NavigationWrapperState extends State<NavigationWrapper> {
  int _index = 0;

  // --- DYNAMIC USER SETTINGS (CENTRALIZED STATE) ---
  double _limitValue = 100.0; // Virtual Breaker
  double _weeklyBudget = 10.0; // Weekly kWh Target
  double _unitRate = 7.50; // Price per Unit

  @override
  Widget build(BuildContext context) {
    final List<Widget> screens = [
      DashboardScreen(threshold: _limitValue, unitRate: _unitRate),
      HistoryScreen(
        threshold: _limitValue,
        weeklyBudget: _weeklyBudget,
        unitRate: _unitRate,
      ),
      SettingsScreen(
        threshold: _limitValue,
        weeklyBudget: _weeklyBudget,
        unitRate: _unitRate,
        onSettingsChanged: (newLimit, newBudget, newRate) {
          setState(() {
            _limitValue = newLimit;
            _weeklyBudget = newBudget;
            _unitRate = newRate;
          });
        },
      ),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: screens),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        onTap: (i) => setState(() => _index = i),
        selectedItemColor: const Color(0xFF00E676),
        unselectedItemColor: const Color.fromARGB(216, 255, 255, 255),
        backgroundColor: const Color(0xFF0A0A0A),
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.bolt_rounded),
            label: "Live",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.analytics_outlined),
            label: "Trends",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings_suggest_outlined),
            label: "System",
          ),
        ],
      ),
    );
  }
}
