class FormationValidation {
  static void validateAssignments(List<Map<String, dynamic>> players) {
    if (players.length != 11) {
      throw const FormatException('Susunan harus berisi tepat 11 pemain.');
    }
    final playerIds = players.map((p) => p['player_id']).toList();
    if (playerIds.any((id) => id is! String || id.isEmpty) ||
        playerIds.toSet().length != 11) {
      throw const FormatException('Pemain harus valid dan tidak boleh ganda.');
    }
    final slots = players.map((p) => p['slot_code']).toList();
    if (slots.any((slot) => slot is! String || slot.isEmpty) ||
        slots.toSet().length != 11) {
      throw const FormatException('Setiap pemain harus memakai slot berbeda.');
    }
  }
}
