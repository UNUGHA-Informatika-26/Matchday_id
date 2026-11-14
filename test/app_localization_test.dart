import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:matchday_id/core/utils/app_localization.dart';

void main() {
  test(
    'Indonesian date symbols are loaded before dates are formatted',
    () async {
      await initializeAppLocalization();

      expect(
        DateFormat('d MMMM yyyy', 'id_ID').format(DateTime(2026, 11, 6)),
        '6 November 2026',
      );
    },
  );
}
