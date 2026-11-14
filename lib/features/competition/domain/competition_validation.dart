class CompetitionValidation {
  static void validateTournament(Map<String, dynamic> values) {
    requiredText(values['name'] as String?, 'Nama turnamen wajib diisi.');
    final capacity = values['max_teams'];
    if (capacity != null && (capacity is! int || capacity < 2)) {
      throw const FormatException('Kuota tim minimal 2.');
    }
    final fee = values['registration_fee'];
    if (fee != null && (fee is! num || fee < 0)) {
      throw const FormatException('Biaya pendaftaran tidak boleh negatif.');
    }
    if (values['competition_format'] != null &&
        !const {
          'league',
          'knockout',
          'group_knockout',
        }.contains(values['competition_format'])) {
      throw const FormatException('Format turnamen tidak dikenal.');
    }
    if (values['status'] != null &&
        !const {
          'draft',
          'published',
          'registration_open',
          'registration_closed',
          'ongoing',
          'completed',
          'cancelled',
        }.contains(values['status'])) {
      throw const FormatException('Status turnamen tidak dikenal.');
    }
    final start = values['start_date'] == null
        ? null
        : DateTime.tryParse('${values['start_date']}');
    final end = values['end_date'] == null
        ? null
        : DateTime.tryParse('${values['end_date']}');
    if ((values['start_date'] != null && start == null) ||
        (values['end_date'] != null && end == null)) {
      throw const FormatException('Tanggal turnamen tidak valid.');
    }
    if (start != null && end != null && end.isBefore(start)) {
      throw const FormatException(
        'Tanggal selesai tidak boleh sebelum tanggal mulai.',
      );
    }
    final deadline = values['registration_deadline'] == null
        ? null
        : DateTime.tryParse('${values['registration_deadline']}');
    if (values['registration_deadline'] != null && deadline == null) {
      throw const FormatException('Batas pendaftaran tidak valid.');
    }
    if (start != null && deadline != null) {
      final deadlineDate = DateTime(
        deadline.year,
        deadline.month,
        deadline.day,
      );
      if (deadlineDate.isAfter(start)) {
        throw const FormatException(
          'Batas pendaftaran harus pada atau sebelum tanggal mulai.',
        );
      }
    }
  }

  static String requiredText(String? value, String message) {
    if (value == null || value.trim().isEmpty) throw FormatException(message);
    return value.trim();
  }

  static int parseScore(String value) {
    final score = int.tryParse(value.trim());
    if (score == null || score < 0) {
      throw const FormatException('Skor harus bilangan bulat nol atau lebih.');
    }
    return score;
  }

  static int? parseCapacity(String value) {
    if (value.trim().isEmpty) return null;
    final capacity = int.tryParse(value.trim());
    if (capacity == null || capacity < 2) {
      throw const FormatException('Kuota tim minimal 2.');
    }
    return capacity;
  }

  static void validateRegistrationDecision(String status, {String? reason}) {
    if (!const {'approved', 'rejected', 'cancelled'}.contains(status)) {
      throw const FormatException('Status pendaftaran tidak dikenal.');
    }
    if (status == 'rejected') {
      requiredText(reason, 'Alasan penolakan wajib diisi.');
    }
  }
}
