import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../workspace/cubit/workspace_cubit.dart';
import '../cubit/competition_cubits.dart';
import '../data/competition_repository.dart';
import '../domain/competition_validation.dart';
import '../../identity/cubit/identity_document_cubit.dart';
import 'poster_crop_screen.dart';

class TournamentFormScreen extends StatefulWidget {
  const TournamentFormScreen({super.key, this.initial});
  final Map<String, dynamic>? initial;

  @override
  State<TournamentFormScreen> createState() => _TournamentFormScreenState();
}

class _TournamentFormScreenState extends State<TournamentFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _location;
  late final TextEditingController _capacity;
  late final TextEditingController _fee;
  DateTime? _start;
  DateTime? _end;
  DateTime? _deadline;
  String _format = 'league';
  String _status = 'draft';
  XFile? _poster;
  String? _posterPath;
  String? _savedId;
  String? _uploadedPosterPath;
  bool _saving = false;
  bool _uploading = false;
  bool _requirementsReady = true;
  String? _error;
  final Set<String> _requiredDocuments = {'identity_card'};

  bool get _editing => widget.initial != null;
  String get _id => '${widget.initial?['id'] ?? _savedId ?? ''}';

  @override
  void initState() {
    super.initState();
    final initial = widget.initial ?? const <String, dynamic>{};
    _name = TextEditingController(text: '${initial['name'] ?? ''}');
    _description = TextEditingController(
      text: '${initial['description'] ?? ''}',
    );
    _location = TextEditingController(text: '${initial['location'] ?? ''}');
    _capacity = TextEditingController(text: '${initial['max_teams'] ?? ''}');
    _fee = TextEditingController(text: '${initial['registration_fee'] ?? 0}');
    _start = DateTime.tryParse('${initial['start_date'] ?? ''}');
    _end = DateTime.tryParse('${initial['end_date'] ?? ''}');
    _deadline = DateTime.tryParse('${initial['registration_deadline'] ?? ''}');
    _format = '${initial['competition_format'] ?? 'league'}';
    _status = '${initial['status'] ?? 'draft'}';
    _posterPath = initial['poster_url'] as String?;
    if (initial['id'] != null) {
      _requirementsReady = false;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          final types = await context
              .read<IdentityDocumentCubit>()
              .loadRequirementTypes('${initial['id']}');
          if (mounted) {
            setState(() {
              _requiredDocuments
                ..addAll(types)
                ..add('identity_card');
              _requirementsReady = true;
            });
          }
        } catch (_) {
          if (mounted) {
            setState(
              () => _error = 'Persyaratan dokumen belum termuat. Tutup lalu buka kembali form agar aturan lama tidak tertimpa.',
            );
          }
        }
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _location.dispose();
    _capacity.dispose();
    _fee.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_editing ? 'Edit turnamen' : 'Buat turnamen')),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Align(
        // Keep the save bar at its intrinsic height. A plain Center expands
        // vertically here and can consume the Scaffold body on web/desktop.
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _saving || !_requirementsReady ? null : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Menyimpan...' : 'Simpan turnamen'),
            ),
          ),
        ),
      ),
    ),
    body: LayoutBuilder(
      builder: (context, constraints) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
              children: [
                _section(
                  'Informasi turnamen',
                  'Nama dan lokasi yang terlihat oleh peserta.',
                  [
                    TextFormField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nama turnamen *',
                      ),
                      validator: (v) => (v == null || v.trim().length < 3)
                          ? 'Nama turnamen minimal 3 karakter.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _description,
                      minLines: 3,
                      maxLines: 6,
                      decoration: const InputDecoration(labelText: 'Deskripsi'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _location,
                      decoration: const InputDecoration(labelText: 'Lokasi'),
                    ),
                  ],
                ),
                _section(
                  'Foto / poster turnamen',
                  'Pilih gambar sampul dari perangkat. Foto ini tampil di daftar dan detail turnamen.',
                  [
                    _posterPreview(),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _saving || _uploading
                              ? null
                              : _choosePoster,
                          icon: const Icon(Icons.image_outlined),
                          label: Text(
                            _poster == null
                                ? 'Pilih foto turnamen'
                                : 'Ganti foto',
                          ),
                        ),
                        if (_poster != null)
                          TextButton.icon(
                            onPressed: _saving || _uploading
                                ? null
                                : () => setState(() {
                                    _poster = null;
                                    _uploadedPosterPath = null;
                                  }),
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Batalkan pilihan'),
                          ),
                        if (_posterPath != null)
                          TextButton.icon(
                            onPressed: _saving || _uploading
                                ? null
                                : _removeSavedPoster,
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Hapus poster tersimpan'),
                          ),
                      ],
                    ),
                    if (_uploading) const LinearProgressIndicator(),
                    if (_error != null)
                      Text(
                        _error!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    if (_savedId != null && _poster != null && !_uploading)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _retryPoster,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Coba upload poster lagi'),
                        ),
                      ),
                  ],
                ),
                _section(
                  'Jadwal dan pendaftaran',
                  'Tanggal dipilih menggunakan kalender perangkat.',
                  [
                    _dateButton(
                      'Tanggal mulai',
                      _start,
                      (value) => setState(() => _start = value),
                    ),
                    _dateButton(
                      'Tanggal selesai',
                      _end,
                      (value) => setState(() => _end = value),
                    ),
                    _dateButton(
                      'Batas pendaftaran',
                      _deadline,
                      (value) => setState(() => _deadline = value),
                      includeTime: true,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _fee,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Biaya (Rp)',
                              prefixText: 'Rp ',
                            ),
                            validator: _validateFee,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _capacity,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Kuota tim',
                            ),
                            validator: _validateCapacity,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                _section(
                  'Format kompetisi',
                  'Format menentukan fase dan informasi kompetisi.',
                  [
                    DropdownButtonFormField<String>(
                      initialValue: _format,
                      decoration: const InputDecoration(labelText: 'Format'),
                      items: const [
                        DropdownMenuItem(
                          value: 'league',
                          child: Text('Liga / Round Robin'),
                        ),
                        DropdownMenuItem(
                          value: 'knockout',
                          child: Text('Sistem Gugur / Knockout'),
                        ),
                        DropdownMenuItem(
                          value: 'group_knockout',
                          child: Text('Fase Grup + Knockout'),
                        ),
                      ],
                      onChanged: (v) => setState(() => _format = v ?? 'league'),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Peraturan rinci belum tersedia di schema turnamen saat ini.',
                      style: TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                _section(
                  'Dokumen pemain',
                  'Pilih dokumen yang wajib diverifikasi sebelum pendaftaran tim disetujui.',
                  [
                    for (final item in const {
                      'identity_card': 'Dokumen identitas pemain',
                      'birth_certificate': 'Akta kelahiran',
                      'player_photo': 'Foto pemain',
                    }.entries)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _requiredDocuments.contains(item.key),
                        title: Text(item.value),
                        subtitle: item.key == 'identity_card'
                            ? const Text('Wajib untuk verifikasi pendaftaran tim.')
                            : null,
                        onChanged: item.key == 'identity_card' ? null : (checked) => setState(() {
                          if (checked == true) {
                            _requiredDocuments.add(item.key);
                          } else {
                            _requiredDocuments.remove(item.key);
                          }
                        }),
                      ),
                  ],
                ),
                _section(
                  'Status',
                  'Draft dapat dilengkapi sebelum pendaftaran dibuka.',
                  [
                    DropdownButtonFormField<String>(
                      initialValue: _status,
                      decoration: const InputDecoration(
                        labelText: 'Status turnamen',
                      ),
                      items: _statusChoices(),
                      onChanged: (v) => setState(() => _status = v ?? 'draft'),
                    ),
                  ],
                ),
                if (_error != null && _savedId == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  List<DropdownMenuItem<String>> _statusChoices() {
    if (!_editing) {
      return const [
        DropdownMenuItem(value: 'draft', child: Text('Simpan sebagai draft')),
        DropdownMenuItem(
          value: 'registration_open',
          child: Text('Publikasikan dan buka pendaftaran'),
        ),
      ];
    }
    const statuses = {
      'draft': 'Draft',
      'published': 'Dipublikasikan',
      'registration_open': 'Pendaftaran dibuka',
      'registration_closed': 'Pendaftaran ditutup',
      'ongoing': 'Berlangsung',
      'completed': 'Selesai',
      'cancelled': 'Dibatalkan',
    };
    return statuses.entries
        .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
        .toList();
  }

  Widget _section(String title, String hint, List<Widget> children) => Card(
    margin: const EdgeInsets.only(bottom: 14),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 3),
          Text(
            hint,
            style: const TextStyle(
              color: AppColors.secondaryText,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    ),
  );

  Widget _dateButton(
    String label,
    DateTime? date,
    ValueChanged<DateTime?> onChanged, {
    bool includeTime = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: OutlinedButton(
      onPressed: _saving
          ? null
          : () => _pickDate(date, onChanged, includeTime: includeTime),
      child: Row(
        children: [
          const Icon(Icons.calendar_month_outlined),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              date == null
                  ? label
                  : '$label: ${DateFormat(includeTime ? 'd MMM yyyy, HH:mm' : 'd MMM yyyy', 'id_ID').format(date)}',
            ),
          ),
          if (date != null)
            IconButton(
              tooltip: 'Hapus tanggal',
              onPressed: () => onChanged(null),
              icon: const Icon(Icons.close, size: 18),
            ),
        ],
      ),
    ),
  );

  Future<void> _pickDate(
    DateTime? current,
    ValueChanged<DateTime?> onChanged, {
    required bool includeTime,
  }) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 8),
    );
    if (picked == null || !mounted) return;
    var value = DateTime(picked.year, picked.month, picked.day);
    if (includeTime) {
      final time = await showTimePicker(
        context: context,
        initialTime: current == null
            ? const TimeOfDay(hour: 23, minute: 59)
            : TimeOfDay.fromDateTime(current),
      );
      if (time == null) return;
      value = DateTime(
        value.year,
        value.month,
        value.day,
        time.hour,
        time.minute,
      );
    }
    onChanged(value);
  }

  Future<void> _choosePoster() async {
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1800,
        maxHeight: 1400,
        imageQuality: 82,
      );
      if (image == null || !mounted) return;
      final sourceBytes = await image.readAsBytes();
      if (!mounted) return;
      final crop = await Navigator.of(context).push<Uint8List>(
        MaterialPageRoute<Uint8List>(
          builder: (_) => PosterCropScreen(imageBytes: sourceBytes),
        ),
      );
      if (crop != null && mounted) {
        setState(() {
          _poster = XFile.fromData(
            crop,
            name: 'tournament-poster.png',
            mimeType: 'image/png',
          );
          _uploadedPosterPath = null;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = 'Tidak dapat memilih atau memotong foto: $error',
        );
      }
    }
  }

  Future<void> _removeSavedPoster() async {
    final storageCubit = context.read<StorageCubit>();
    final tournamentCubit = context.read<TournamentCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus poster tersimpan?'),
        content: const Text(
          'Poster ini tidak akan tampil lagi pada detail turnamen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final tournamentId = _editing ? '${widget.initial!['id']}' : _savedId;
      if (tournamentId != null) {
        await tournamentCubit.save({'poster_url': null}, id: tournamentId);
        final saveError = tournamentCubit.state.error;
        if (saveError != null) throw StateError(saveError);
      }
      await storageCubit.delete('tournament-posters', _posterPath!);
      final storageError = storageCubit.state.error;
      if (storageError != null) throw StateError(storageError);
      if (mounted) {
        setState(() {
          _posterPath = null;
          _poster = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Poster belum dihapus. Coba lagi.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _posterPreview() {
    final hasImage = _poster != null || (_posterPath?.isNotEmpty ?? false);
    late final Widget preview;
    if (_poster != null) {
      preview = FutureBuilder<Uint8List>(
        future: _poster!.readAsBytes(),
        builder: (context, snapshot) => _posterFrame(
          snapshot.hasData
              ? Image.memory(snapshot.data!, fit: BoxFit.cover)
              : const Center(child: CircularProgressIndicator()),
        ),
      );
    } else if (_posterPath != null && _posterPath!.isNotEmpty) {
      preview = FutureBuilder<String>(
        future: context.read<CompetitionRepository>().signedMediaUrl(
          'tournament-posters',
          _posterPath!,
        ),
        builder: (context, snapshot) => _posterFrame(
          snapshot.hasData
              ? Image.network(snapshot.data!, fit: BoxFit.cover)
              : const Center(child: Icon(Icons.image_outlined, size: 40)),
        ),
      );
    } else {
      preview = _posterFrame(const SizedBox.expand());
    }

    return Material(
      color: AppColors.secondaryBackground,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _saving || _uploading ? null : _choosePoster,
        child: Stack(
          children: [
            preview,
            if (!hasImage)
              Positioned.fill(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.add_photo_alternate_outlined,
                      size: 38,
                      color: AppColors.green,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Ketuk untuk memilih foto/poster',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'JPG, PNG, atau WebP',
                      style: TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            if (hasImage)
              const Positioned(
                right: 10,
                bottom: 10,
                child: Chip(
                  avatar: Icon(Icons.edit_outlined, size: 16),
                  label: Text('Ganti foto'),
                  visualDensity: VisualDensity.compact,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _posterFrame(Widget child) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: SizedBox(height: 168, width: double.infinity, child: child),
  );

  String? _validateCapacity(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final n = int.tryParse(value.trim());
    return n == null || n < 2 ? 'Kuota minimal 2 tim.' : null;
  }

  String? _validateFee(String? value) {
    final n = num.tryParse((value ?? '').trim().isEmpty ? '0' : value!.trim());
    return n == null || n < 0 ? 'Biaya harus nol atau lebih.' : null;
  }

  Future<void> _save() async {
    final workspaceCubit = context.read<WorkspaceCubit>();
    final identityDocumentsCubit = context.read<IdentityDocumentCubit>();
    if (!_form.currentState!.validate()) return;
    final fee = num.tryParse(_fee.text.trim().isEmpty ? '0' : _fee.text.trim());
    final capacity = _capacity.text.trim().isEmpty
        ? null
        : int.tryParse(_capacity.text.trim());
    if (_start != null && _end != null && _end!.isBefore(_start!)) {
      setState(
        () => _error = 'Tanggal selesai harus sama atau setelah tanggal mulai.',
      );
      return;
    }
    if (_deadline != null &&
        _start != null &&
        _deadline!.isAfter(
          DateTime(_start!.year, _start!.month, _start!.day, 23, 59),
        )) {
      setState(() => _error = 'Batas pendaftaran harus sebelum tanggal mulai.');
      return;
    }
    if (_status == 'registration_open' &&
        widget.initial?['status'] != 'registration_open') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Buka pendaftaran sekarang?'),
          content: const Text(
            'Turnamen akan terlihat oleh manager dan menerima pendaftaran sesuai aturan database.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Periksa lagi'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Buka pendaftaran'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    if (_editing) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Simpan perubahan turnamen?'),
          content: const Text(
            'Informasi turnamen dan poster yang dipilih akan diperbarui.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Periksa lagi'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.save_outlined),
              label: const Text('Simpan perubahan'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    final values = <String, dynamic>{
      'name': _name.text.trim(),
      'description': _description.text.trim().isEmpty
          ? null
          : _description.text.trim(),
      'location': _location.text.trim().isEmpty ? null : _location.text.trim(),
      'start_date': _start == null
          ? null
          : DateFormat('yyyy-MM-dd').format(_start!),
      'end_date': _end == null ? null : DateFormat('yyyy-MM-dd').format(_end!),
      'registration_deadline': _deadline?.toIso8601String(),
      'registration_fee': fee,
      'max_teams': capacity,
      'competition_format': _format,
      'status': _status,
      if (_poster == null && _posterPath == null) 'poster_url': null,
    };
    try {
      CompetitionValidation.validateTournament(values);
    } catch (error) {
      setState(
        () => _error = error.toString().replaceFirst('FormatException: ', ''),
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final cubit = context.read<TournamentCubit>();
      if (_editing) {
        await cubit.save(values, id: '${widget.initial!['id']}');
        if (cubit.state.error != null) throw StateError(cubit.state.error!);
        _savedId = '${widget.initial!['id']}';
      } else if (_savedId == null) {
        _savedId = await cubit.create(values);
        if (cubit.state.error != null) throw StateError(cubit.state.error!);
      }
      if (_poster != null) {
        await _uploadPoster();
        if (_error != null) return;
      }
      await identityDocumentsCubit.saveRequirementTypes(
        _id,
        _requiredDocuments.toList(),
      );
      await workspaceCubit.load();
      if (mounted) context.pop(true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              'Turnamen belum tersimpan. Periksa data dan koneksi, lalu coba lagi. ($error)',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _uploading = false;
        });
      }
    }
  }

  Future<void> _retryPoster() async {
    if (_savedId == null || _poster == null) return;
    final workspaceCubit = context.read<WorkspaceCubit>();
    final identityDocumentsCubit = context.read<IdentityDocumentCubit>();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _uploadPoster();
      if (_error != null) return;
      await identityDocumentsCubit.saveRequirementTypes(
        _id,
        _requiredDocuments.toList(),
      );
      await workspaceCubit.load();
      if (mounted) context.pop(true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = 'Poster belum tersimpan. Silakan coba lagi. ($error)',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _uploading = false;
        });
      }
    }
  }

  Future<void> _uploadPoster() async {
    final storageCubit = context.read<StorageCubit>();
    final tournamentCubit = context.read<TournamentCubit>();
    setState(() {
      _uploading = true;
      _error = null;
    });
    final path =
        _uploadedPosterPath ??
        await storageCubit.upload(
          bucket: 'tournament-posters',
          pathPrefix: _id,
          file: _poster!,
          allowPdf: false,
        );
    if (path == null) {
      setState(
        () => _error =
            'Poster gagal diunggah. ${storageCubit.state.error ?? 'Periksa koneksi dan izin Storage lalu coba lagi.'}',
      );
      return;
    }
    _uploadedPosterPath = path;
    await tournamentCubit.save({'poster_url': path}, id: _id);
    if (tournamentCubit.state.error != null) {
      setState(
        () => _error = 'Poster sudah diunggah, tetapi tautan belum tersimpan. Coba simpan lagi.',
      );
      return;
    }
    setState(() {
      _posterPath = path;
      _poster = null;
      _uploadedPosterPath = null;
    });
  }
}
