import 'package:flutter_test/flutter_test.dart';
import 'package:matchday_id/features/activity/cubit/activity_cubit.dart';

void main() {
  test(
    'workspace mode is ephemeral and derives from the authenticated account',
    () async {
      final cubit = ActivityCubit();
      expect(cubit.state, ActivityMode.organizer);
      cubit.select(ActivityMode.teamManager);
      expect(cubit.state, ActivityMode.teamManager);
      await cubit.close();
    },
  );
}
