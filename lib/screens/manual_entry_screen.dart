import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/data_service.dart';

class ManualEntryScreen extends StatefulWidget {
  const ManualEntryScreen({super.key});

  @override
  State<ManualEntryScreen> createState() => _ManualEntryScreenState();
}

class _ManualEntryScreenState extends State<ManualEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _wattsController = TextEditingController();
  final _pfController = TextEditingController();

  final DataService _dataService = DataService();
  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _wattsController.dispose();
    _pfController.dispose();
    super.dispose();
  }

  void _saveAppliance() async {
    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);

      String name = _nameController.text.trim();
      double watts = double.parse(_wattsController.text.trim());
      double pf = double.parse(_pfController.text.trim());

      // Push to Firebase using the DataService we upgraded!
      await _dataService.saveAppliance(name, watts, pf);

      if (mounted) {
        setState(() => _isLoading = false);
        // Show a success message
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF00E676),
            content: Text(
              "$name successfully calibrated!",
              style: GoogleFonts.rajdhani(
                color: Colors.black,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
        // Go back to the dashboard
        Navigator.pop(context);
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
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          "MANUAL CALIBRATION",
          style: GoogleFonts.orbitron(
            letterSpacing: 2,
            fontSize: 16,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(25),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Define Appliance Signature",
                style: GoogleFonts.rajdhani(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                "Enter the physical hardware specifications below.",
                style: GoogleFonts.rajdhani(
                  fontSize: 14,
                  color: Colors.white54,
                ),
              ),
              const SizedBox(height: 30),

              // --- NAME INPUT ---
              _buildTextField(
                controller: _nameController,
                label: "Appliance Name",
                hint: "e.g., Living Room Fan",
                icon: Icons.edit_note,
                keyboardType: TextInputType.text,
                validator: (val) =>
                    val == null || val.isEmpty ? "Name is required" : null,
              ),
              const SizedBox(height: 20),

              // --- WATTS INPUT ---
              _buildTextField(
                controller: _wattsController,
                label: "Active Power (Watts)",
                hint: "e.g., 65.0",
                icon: Icons.bolt,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (val) {
                  if (val == null || val.isEmpty) return "Watts are required";
                  if (double.tryParse(val) == null)
                    return "Must be a valid number";
                  return null;
                },
              ),
              const SizedBox(height: 20),

              // --- PF INPUT ---
              _buildTextField(
                controller: _pfController,
                label: "Power Factor (0.01 - 1.00)",
                hint: "e.g., 0.70",
                icon: Icons.analytics_outlined,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (val) {
                  if (val == null || val.isEmpty)
                    return "Power Factor is required";
                  double? pf = double.tryParse(val);
                  if (pf == null) return "Must be a valid number";
                  if (pf <= 0 || pf > 1.0)
                    return "PF must be between 0.01 and 1.00";
                  return null;
                },
              ),

              const SizedBox(height: 40),

              // --- SAVE BUTTON ---
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _saveAppliance,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00E676),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.black)
                      : Text(
                          "INJECT INTO AI CORE",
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
        ),
      ),
    );
  }

  // Helper widget to keep the form UI perfectly clean
  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    required TextInputType keyboardType,
    required String? Function(String?) validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Color(0xFF00E676)),
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white24),
        prefixIcon: Icon(icon, color: Colors.white54),
        filled: true,
        fillColor: Colors.white.withOpacity(0.05),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: Color(0xFF00E676), width: 1.5),
        ),
        errorStyle: const TextStyle(color: Colors.redAccent),
      ),
      validator: validator,
    );
  }
}
