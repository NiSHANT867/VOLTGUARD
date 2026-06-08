import 'package:firebase_database/firebase_database.dart';

class DataService {
  // 1. Reference to the main live sensor data
  final DatabaseReference _dbRef = FirebaseDatabase.instance.ref("voltguard");

  // 2. Reference to the new custom user profiles folder
  final DatabaseReference _profilesRef = FirebaseDatabase.instance.ref(
    "voltguard/user_profiles",
  );

  // Stream that pushes the live sensor data snapshot (V, I, P, PF, Freq) to the UI
  Stream<DatabaseEvent> get liveDataStream => _dbRef.onValue;

  // Stream that pushes the list of custom user-calibrated appliances
  Stream<DatabaseEvent> get userProfilesStream => _profilesRef.onValue;

  // Write Function: Saves a newly calibrated appliance to Firebase
  Future<void> saveAppliance(String name, double watts, double pf) async {
    try {
      // .push() automatically generates a unique ID for every new appliance
      // so if the user adds two "Mobile Chargers", it won't overwrite the first one!
      await _profilesRef.push().set({
        'name': name,
        'watts': watts,
        'pf': pf,
        'timestamp': ServerValue.timestamp, // Good practice for sorting later
      });
      print("Appliance '$name' saved successfully to Firebase!");
    } catch (e) {
      print("Error saving appliance to Firebase: $e");
    }
  }

  // Delete Function: Removes an appliance from Firebase using its exact unique key
  Future<void> deleteAppliance(String key) async {
    try {
      // THE FIX: We don't need to search by name anymore.
      // The dashboard passes the exact unique push ID (key), so we delete it instantly.
      await _profilesRef.child(key).remove();

      print("Appliance with key '$key' deleted successfully from Firebase!");
    } catch (e) {
      print("Error deleting appliance: $e");
    }
  }
}
