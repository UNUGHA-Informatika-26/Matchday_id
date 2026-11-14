import 'package:flutter_bloc/flutter_bloc.dart';

enum ActivityMode { organizer, teamManager }

class ActivityCubit extends Cubit<ActivityMode> {
  ActivityCubit() : super(ActivityMode.organizer);

  void select(ActivityMode mode) => emit(mode);
}
