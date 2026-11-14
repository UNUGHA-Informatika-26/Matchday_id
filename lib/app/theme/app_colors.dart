import 'package:flutter/material.dart';

abstract final class AppColors {
  static const background = Color(0xFFFFFFFF);
  static const secondaryBackground = Color(0xFFF5F7FB);
  static const primaryText = Color(0xFF192536);
  static const secondaryText = Color(0xFF778397);
  static const primaryBlue = Color(0xFF1769FF);
  static const navy = Color(0xFF152640);
  static const softBlue = Color(0xFFEAF1FF);
  // Legacy names retained to avoid touching feature and business logic files.
  static const green = primaryBlue;
  static const softSage = softBlue;
  static const gold = Color(0xFFD6B879);
  static const border = Color(0xFFE5EAF2);
  static const success = Color(0xFF39845E);
  static const warning = Color(0xFFD9A441);
  static const error = Color(0xFFD9534F);
}
