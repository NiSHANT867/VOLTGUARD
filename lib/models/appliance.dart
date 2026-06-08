import 'package:flutter/material.dart';

class Appliance {
  final String name;
  final String power; // This handles our new "XX.XW \n 0.XXX kWh/hr" text
  final IconData icon;
  final Color color; // This handles the dynamic Green/Grey states

  Appliance({
    required this.name,
    required this.power,
    required this.icon,
    required this.color,
  });
}
