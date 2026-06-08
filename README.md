<<<<<<< HEAD
# virtualmeter

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
=======
# ⚡ Volt-Guard AI

Volt-Guard AI is a commercial-grade Smart Home Power Monitoring application built with Flutter. It tracks real-time power consumption and utilizes a custom **Non-Intrusive Load Monitoring (NILM)** engine to deduce exactly which appliances are running in your house using only a single master hardware sensor.

## 🧠 Core Architecture & AI Engine

Unlike basic smart meters that only show total usage, Volt-Guard AI acts as a digital brain for the power grid:

* **Recursive Combinatorial AI:** Uses a 0/1 Knapsack Depth-First Search (DFS) algorithm to evaluate every possible combination of calibrated appliances against live grid wattage.
* **Strict Boundary Constraints:** Devices are mathematically locked to their exact signatures. The AI does not "stretch" watts; instead, it perfectly isolates known devices and filters all unexplained power into a dynamic **Unknown Load** tracker.
* **Event-Driven State Machine:** The AI relies on real-time spike/drop events to build an active registry, avoiding the volatility of guessing based purely on total live wattage.

## ✨ Key Features

* **Smart Differential Calibration:** Calibrate new appliances without turning off your whole house. The app locks a live baseline and waits for a +3.0W spike.
* **Inrush Current Bypass:** Features a strict 25-second hardware stabilization timer to safely bypass volatile capacitive loads (like AC compressors and laptop bricks) before extracting the pure Delta signature.
* **Real-Time Dashboard:** A gorgeous, sub-second latency UI featuring Syncfusion radial gauges for System Health, Watts, Voltage, Current, and Power Factor.
* **Live Cost & Duration Tracking:** Automatically tracks active session durations and calculates real-time cost (₹/kWh) the moment an appliance turns on.
* **Optimistic UI Deletion:** Swipe-to-delete device management perfectly synced with Firebase to eliminate ghost data and UI lag.

## 🛠️ Tech Stack

* **Frontend:** Flutter & Dart
* **Backend/Database:** Firebase Realtime Database
* **Key Packages:** `google_fonts`, `font_awesome_flutter`, `syncfusion_flutter_gauges`, `firebase_database`

## 🚀 Getting Started

### Prerequisites
* Flutter SDK (v3.0+)
* A Firebase project with Realtime Database enabled.
* A physical ESP32/Arduino power sensor pushing telemetry to the database.

### Installation
1. Clone the repository:
   ```bash
   git clone [https://github.com/yourusername/volt-guard-ai.git](https://github.com/yourusername/volt-guard-ai.git)
>>>>>>> e12c7523d3c803d5eebd41d6ce2900d302e72dbe
