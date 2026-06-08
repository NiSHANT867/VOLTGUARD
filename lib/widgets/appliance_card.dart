import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/appliance.dart';

class ApplianceCard extends StatelessWidget {
  final Appliance appliance;

  const ApplianceCard({super.key, required this.appliance});

  @override
  Widget build(BuildContext context) {
    // We use a transparent internal background because the glowing border
    // is now handled by the Dashboard wrapper!
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          // --- DYNAMIC ICON CONTAINER ---
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              // The icon background faintly matches its active/offline color
              color: appliance.color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(appliance.icon, color: appliance.color, size: 24),
          ),

          const SizedBox(width: 20),

          // --- TEXT DETAILS ---
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  appliance.name,
                  style: GoogleFonts.rajdhani(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  appliance.power, // Prints the Watts and kWh/hr
                  style: GoogleFonts.rajdhani(
                    color:
                        appliance.color, // Text color matches the active state
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
