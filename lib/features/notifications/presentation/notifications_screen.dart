import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../competition/cubit/competition_cubits.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<NotificationCubit>().load(),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifikasi')),
    body: BlocBuilder<NotificationCubit, FeatureState>(
      builder: (context, state) {
        if (state.loading && state.items.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state.error != null && state.items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(state.error!),
            ),
          );
        }
        if (state.items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 66,
                    height: 66,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.notifications_none_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Semua tenang',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Notifikasi turnamen akan tampil di sini.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF89919B)),
                  ),
                ],
              ),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: context.read<NotificationCubit>().load,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            children: state.items
                .map(
                  (n) => Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: n['is_read'] == true
                            ? const Color(0xFFF4F7FC)
                            : Theme.of(context).colorScheme.primaryContainer,
                        child: Icon(
                          n['is_read'] == true
                              ? Icons.notifications_none_rounded
                              : Icons.notifications_active_rounded,
                          color: Theme.of(context).colorScheme.primary,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        '${n['title']}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${n['message']}',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      trailing: n['is_read'] == true
                          ? null
                          : IconButton(
                              tooltip: 'Tandai dibaca',
                              icon: const Icon(Icons.done_rounded),
                              onPressed: () => context
                                  .read<NotificationCubit>()
                                  .markRead('${n['id']}', true),
                            ),
                    ),
                  ),
                )
                .toList(),
          ),
        );
      },
    ),
  );
}
