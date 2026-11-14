import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../cubit/identity_document_cubit.dart';
import '../data/identity_document_repository.dart';

class IdentityDocumentsScreen extends StatefulWidget {
  const IdentityDocumentsScreen({
    super.key,
    required this.registrationId,
    required this.organizer,
  });
  final String registrationId;
  final bool organizer;

  @override
  State<IdentityDocumentsScreen> createState() =>
      _IdentityDocumentsScreenState();
}

class _IdentityDocumentsScreenState extends State<IdentityDocumentsScreen> {
  final Map<String, TextEditingController> _identityControllers = {};
  final Map<String, Future<String>> _signedUrls = {};

  @override
  void dispose() {
    for (final controller in _identityControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<IdentityDocumentCubit>().load(
        widget.registrationId,
        organizer: widget.organizer,
      );
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Verifikasi pemain')),
    body: BlocBuilder<IdentityDocumentCubit, IdentityDocumentState>(
      builder: (context, state) {
        if (state.loading) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state.error != null && state.registration == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(state.error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => context.read<IdentityDocumentCubit>().load(
                      widget.registrationId,
                      organizer: widget.organizer,
                    ),
                    child: const Text('Coba lagi'),
                  ),
                ],
              ),
            ),
          );
        }
        final registration = state.registration;
        if (registration == null) return const SizedBox.shrink();
        final tournament = registration['tournaments'] is Map
            ? (registration['tournaments'] as Map)['name']
            : 'Turnamen';
        final team = registration['teams'] is Map
            ? (registration['teams'] as Map)['name']
            : 'Tim';
        final requiredDocuments =
            state.players.length * state.requirements.length;
        final verifiedDocuments = state.documents.where((document) {
          if (document['status'] != 'verified') return false;
          return state.requirements.any(
            (requirement) =>
                requirement['document_type'] == document['document_type'],
          );
        }).length;
        return RefreshIndicator(
          onRefresh: () => context.read<IdentityDocumentCubit>().load(
            widget.registrationId,
            organizer: widget.organizer,
          ),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: ListTile(
                  title: Text('$team'),
                  subtitle: Text(
                    '$tournament | Status pendaftaran: ${registration['status']}',
                  ),
                ),
              ),
              if (state.requirements.isNotEmpty && state.players.isNotEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.organizer
                              ? 'Pemeriksaan dokumen: $verifiedDocuments dari $requiredDocuments valid'
                              : 'Status berkas: $verifiedDocuments dari $requiredDocuments terverifikasi',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 10),
                        LinearProgressIndicator(
                          value: requiredDocuments == 0
                              ? 0.0
                              : (verifiedDocuments / requiredDocuments)
                                    .clamp(0.0, 1.0)
                                    .toDouble(),
                        ),
                        if (widget.organizer) ...[
                          const SizedBox(height: 8),
                          const Text(
                            'Setujui pendaftaran setelah setiap kartu identitas diperiksa dan ditandai valid.',
                            style: TextStyle(color: Colors.black54),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              const Text(
                'Unggah kartu identitas setiap pemain. Nomor NIK hanya dapat dilihat manager tim dan panitia turnamen terkait.',
                style: TextStyle(color: Colors.black54),
              ),
              if (state.requirements.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Panitia belum menetapkan dokumen wajib untuk turnamen ini.',
                    ),
                  ),
                ),
              if (state.players.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Roster pemain belum tersedia.'),
                  ),
                ),
              for (final player in state.players) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 6),
                  child: Text(
                    '${player['player_name'] ?? player['name'] ?? 'Pemain'} | No. ${player['jersey_number'] ?? '-'}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                for (final requirement in state.requirements)
                  _documentTile(context, state, player, requirement),
              ],
              if (state.error != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    state.error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              if (state.saving) const LinearProgressIndicator(),
              const SizedBox(height: 26),
            ],
          ),
        );
      },
    ),
  );

  Widget _documentTile(
    BuildContext context,
    IdentityDocumentState state,
    Map<String, dynamic> player,
    Map<String, dynamic> requirement,
  ) {
    final playerId = '${player['player_id'] ?? player['id']}';
    final type = '${requirement['document_type']}';
    Map<String, dynamic>? doc;
    for (final item in state.documents) {
      if ('${item['player_id']}' == playerId &&
          '${item['document_type']}' == type) {
        doc = item;
        break;
      }
    }
    final status = '${doc?['status'] ?? 'missing'}';
    final identityController = type == 'identity_card' && !state.organizer
        ? _identityControllers.putIfAbsent(
            '$playerId:$type',
            () =>
                TextEditingController(text: '${doc?['identity_number'] ?? ''}'),
          )
        : null;
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Icon(
              status == 'verified'
                  ? Icons.verified_outlined
                  : status == 'rejected'
                  ? Icons.error_outline
                  : Icons.description_outlined,
              color: status == 'verified'
                  ? Colors.green
                  : status == 'rejected'
                  ? Colors.red
                  : null,
            ),
            title: Text(_typeLabel(type)),
            subtitle: Text(
              status == 'missing'
                  ? 'Belum diunggah'
                  : '${_statusLabel(status)}${doc?['rejection_reason'] == null ? '' : '\nAlasan: ${doc?['rejection_reason']}'}${type == 'identity_card' ? '\nNIK: ${doc?['identity_number'] ?? 'Belum tercatat'}' : ''}',
            ),
            trailing: _documentTrailing(
              context,
              state,
              doc: doc,
              status: status,
              playerId: playerId,
              type: type,
              identityNumber: identityController?.text,
            ),
          ),
          if (doc != null && doc['object_path'] != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _documentThumbnail(context, '${doc['object_path']}'),
              ),
            ),
          if (identityController != null &&
              (status == 'missing' || status == 'rejected'))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: TextField(
                controller: identityController,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(16),
                ],
                decoration: const InputDecoration(
                  labelText: 'Nomor NIK (16 digit)',
                  prefixIcon: Icon(Icons.badge_outlined),
                  helperText:
                      'Nomor ini dikirim hanya untuk verifikasi turnamen.',
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _documentThumbnail(BuildContext context, String path) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () => _preview(context, path),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 112,
        height: 76,
        child: FutureBuilder<String>(
          future: _signedUrls.putIfAbsent(
            path,
            () => context.read<IdentityDocumentRepository>().signedUrl(path),
          ),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const ColoredBox(
                color: Color(0xFFF1F3F5),
                child: Icon(Icons.broken_image_outlined),
              );
            }
            if (!snapshot.hasData) {
              return const ColoredBox(
                color: Color(0xFFF1F3F5),
                child: Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }
            return Image.network(
              snapshot.data!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const ColoredBox(
                color: Color(0xFFF1F3F5),
                child: Icon(Icons.broken_image_outlined),
              ),
            );
          },
        ),
      ),
    ),
  );

  Widget _documentTrailing(
    BuildContext context,
    IdentityDocumentState state, {
    required Map<String, dynamic>? doc,
    required String status,
    required String playerId,
    required String type,
    required String? identityNumber,
  }) {
    if (doc == null) {
      if (state.organizer) return const Text('Belum ada');
      if (status == 'missing' || status == 'rejected') {
        return IconButton(
          tooltip: status == 'rejected' ? 'Perbaiki dokumen' : 'Unggah dokumen',
          onPressed: state.saving
              ? null
              : () => _upload(context, playerId, type, identityNumber),
          icon: const Icon(Icons.upload_file_outlined),
        );
      }
      return const Icon(Icons.lock_outline);
    }
    return Wrap(
      spacing: 0,
      children: [
        IconButton(
          tooltip: 'Lihat dokumen',
          onPressed: () => _preview(context, '${doc['object_path']}'),
          icon: const Icon(Icons.visibility_outlined),
        ),
        if (state.organizer && status == 'pending') ...[
          IconButton(
            tooltip: 'Tandai valid',
            onPressed: state.saving
                ? null
                : () => context.read<IdentityDocumentCubit>().decide(
                    id: '${doc['id']}',
                    verified: true,
                  ),
            color: Colors.green,
            icon: const Icon(Icons.check_circle_outline),
          ),
          IconButton(
            tooltip: 'Tolak dengan alasan',
            onPressed: state.saving
                ? null
                : () => _reject(context, '${doc['id']}'),
            color: Colors.red,
            icon: const Icon(Icons.cancel_outlined),
          ),
        ],
      ],
    );
  }

  Future<void> _upload(
    BuildContext context,
    String playerId,
    String type,
    String? identityNumber,
  ) async {
    if (type == 'identity_card' &&
        (identityNumber == null ||
            !RegExp(r'^\d{16}$').hasMatch(identityNumber))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Isi nomor NIK 16 digit terlebih dahulu.'),
        ),
      );
      return;
    }
    final consent = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Persetujuan penggunaan dokumen'),
        content: const Text(
          'Saya menyetujui dokumen ini digunakan panitia turnamen untuk memverifikasi identitas dan kelayakan pemain. Dokumen dibagikan hanya kepada manager tim dan panitia turnamen ini. (Persetujuan v1)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Setuju & lanjut'),
          ),
        ],
      ),
    );
    if (consent != true || !context.mounted) return;
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1800,
      maxHeight: 1800,
      imageQuality: 82,
    );
    if (file == null || !context.mounted) return;
    await context.read<IdentityDocumentCubit>().upload(
      registrationId: widget.registrationId,
      playerId: playerId,
      documentType: type,
      identityNumber: identityNumber,
      file: file,
    );
  }

  Future<void> _reject(BuildContext context, String id) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Alasan penolakan'),
        content: TextField(
          controller: controller,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Jelaskan perbaikan yang diperlukan',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, controller.text),
            child: const Text('Tolak dokumen'),
          ),
        ],
      ),
    );
    if (reason != null && context.mounted) {
      await context.read<IdentityDocumentCubit>().decide(
        id: id,
        verified: false,
        reason: reason,
      );
    }
  }

  Future<void> _preview(BuildContext context, String path) async {
    try {
      final url = await context.read<IdentityDocumentRepository>().signedUrl(
        path,
      );
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialog) => Dialog(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Dokumen privat | tautan berlaku 60 detik'),
                const SizedBox(height: 12),
                Image.network(
                  url,
                  errorBuilder: (_, __, ___) => const Text(
                    'Dokumen tidak dapat ditampilkan sebagai gambar.',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Dokumen tidak dapat dibuka. Periksa izin dan koneksi.',
            ),
          ),
        );
      }
    }
  }

  String _typeLabel(String type) => switch (type) {
    'identity_card' => 'Dokumen identitas',
    'birth_certificate' => 'Akta kelahiran',
    'player_photo' => 'Foto pemain',
    _ => 'Dokumen',
  };

  String _statusLabel(String status) => switch (status) {
    'verified' => 'Terverifikasi',
    'rejected' => 'Perlu diperbaiki',
    'pending' => 'Menunggu verifikasi',
    _ => status,
  };
}
