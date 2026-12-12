import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient get _db => Supabase.instance.client;
const photoBucket = 'patient-photos';

final _rng = Random.secure();

/// UUID v4 (id da foto = nome do arquivo no storage).
String newUuid() {
  final b = List<int>.generate(16, (_) => _rng.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

DateTime? _dt(Object? v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

enum ConsentKind {
  armazenamento('armazenamento', 'Registro e armazenamento de imagens'),
  divulgacao('divulgacao', 'Divulgação de imagens');

  const ConsentKind(this.dbValue, this.label);
  final String dbValue;
  final String label;
}

class PhotoConsent {
  const PhotoConsent({required this.kind, required this.granted, required this.declaredBy, required this.recordedAt, this.recordedByName, this.notes});
  final ConsentKind kind;
  final bool granted;
  final String declaredBy;
  final DateTime? recordedAt;
  final String? recordedByName;
  final String? notes;

  factory PhotoConsent.fromMap(Map<String, dynamic> m) => PhotoConsent(
        kind: m['kind'] == 'divulgacao' ? ConsentKind.divulgacao : ConsentKind.armazenamento,
        granted: (m['granted'] ?? false) as bool,
        declaredBy: (m['declared_by'] ?? '') as String,
        recordedAt: _dt(m['recorded_at']),
        recordedByName: m['recorded_by_name'] as String?,
        notes: m['notes'] as String?,
      );
}

class PatientPhoto {
  const PatientPhoto({
    required this.id,
    required this.patientId,
    this.sessionId,
    required this.storagePath,
    required this.takenAt,
    this.procedureName,
    this.sessionLabel,
    this.angle,
    this.caption,
    this.notes,
    this.createdByName,
    this.url,
  });

  final String id;
  final String patientId;
  final String? sessionId;
  final String storagePath;
  final DateTime takenAt;
  final String? procedureName;
  final String? sessionLabel;
  final String? angle;
  final String? caption;
  final String? notes;
  final String? createdByName;

  /// URL assinada temporária (bucket privado).
  final String? url;

  String get title => [procedureName, sessionLabel].where((e) => (e ?? '').isNotEmpty).join(' · ');

  PatientPhoto withUrl(String? u) => PatientPhoto(
        id: id,
        patientId: patientId,
        sessionId: sessionId,
        storagePath: storagePath,
        takenAt: takenAt,
        procedureName: procedureName,
        sessionLabel: sessionLabel,
        angle: angle,
        caption: caption,
        notes: notes,
        createdByName: createdByName,
        url: u,
      );

  factory PatientPhoto.fromMap(Map<String, dynamic> m) => PatientPhoto(
        id: m['id'] as String,
        patientId: m['patient_id'] as String,
        sessionId: m['session_id'] as String?,
        storagePath: m['storage_path'] as String,
        takenAt: _dt(m['taken_at']) ?? DateTime.now(),
        procedureName: m['procedure_name'] as String?,
        sessionLabel: m['session_label'] as String?,
        angle: m['angle'] as String?,
        caption: m['caption'] as String?,
        notes: m['notes'] as String?,
        createdByName: m['created_by_name'] as String?,
      );
}

/// Ordena da mais antiga para a mais recente e sugere inicial/intermediária/atual.
({PatientPhoto? first, PatientPhoto? middle, PatientPhoto? last}) evolutionTrio(List<PatientPhoto> photos) {
  if (photos.isEmpty) return (first: null, middle: null, last: null);
  final s = [...photos]..sort((a, b) => a.takenAt.compareTo(b.takenAt));
  return (
    first: s.first,
    middle: s.length >= 3 ? s[s.length ~/ 2] : null,
    last: s.length >= 2 ? s.last : null,
  );
}

class PhotosRepository {
  const PhotosRepository();

  Future<Map<ConsentKind, PhotoConsent>> consents(String patientId) async {
    final rows = await _db.from('current_photo_consents').select().eq('patient_id', patientId);
    return {for (final r in rows) PhotoConsent.fromMap(r).kind: PhotoConsent.fromMap(r)};
  }

  Future<List<PhotoConsent>> consentHistory(String patientId) async {
    final rows = await _db
        .from('photo_consents')
        .select()
        .eq('patient_id', patientId)
        .order('recorded_at', ascending: false);
    return rows.map(PhotoConsent.fromMap).toList();
  }

  Future<void> recordConsent({
    required String patientId,
    required ConsentKind kind,
    required bool granted,
    required String declaredBy,
    String? notes,
  }) async {
    await _db.from('photo_consents').insert({
      'patient_id': patientId,
      'kind': kind.dbValue,
      'granted': granted,
      'declared_by': declaredBy.trim(),
      'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
    });
  }

  /// Fotos ativas com URL assinada (válida por 1 hora).
  Future<List<PatientPhoto>> list(String patientId) async {
    final rows = await _db
        .from('patient_photos')
        .select()
        .eq('patient_id', patientId)
        .eq('archived', false)
        .order('taken_at', ascending: false);
    final photos = rows.map(PatientPhoto.fromMap).toList();
    if (photos.isEmpty) return photos;
    final signed = await _db.storage.from(photoBucket).createSignedUrls(photos.map((p) => p.storagePath).toList(), 3600);
    final byPath = {for (final s in signed) s.path: s.signedUrl};
    return [for (final p in photos) p.withUrl(byPath[p.storagePath])];
  }

  Future<void> upload({
    required String patientId,
    required String photoId,
    required Uint8List bytes,
    required String extension,
    required DateTime takenAt,
    String? sessionId,
    String? procedureName,
    String? sessionLabel,
    String? angle,
    String? caption,
    String? notes,
  }) async {
    final ext = extension.toLowerCase() == 'jpeg' ? 'jpg' : extension.toLowerCase();
    final path = '$patientId/$photoId.$ext';
    final mime = switch (ext) { 'png' => 'image/png', 'webp' => 'image/webp', _ => 'image/jpeg' };
    await _db.storage.from(photoBucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime, upsert: false));
    String? t(String? v) => (v ?? '').trim().isEmpty ? null : v!.trim();
    await _db.from('patient_photos').insert({
      'id': photoId,
      'patient_id': patientId,
      'session_id': sessionId,
      'storage_path': path,
      'taken_at': takenAt.toUtc().toIso8601String(),
      'procedure_name': t(procedureName),
      'session_label': t(sessionLabel),
      'angle': t(angle),
      'caption': t(caption),
      'notes': t(notes),
    });
  }

  Future<void> updateInfo(String id, {String? caption, String? notes, String? sessionLabel, String? angle}) async {
    String? t(String? v) => (v ?? '').trim().isEmpty ? null : v!.trim();
    await _db.from('patient_photos').update({
      'caption': t(caption),
      'notes': t(notes),
      'session_label': t(sessionLabel),
      'angle': t(angle),
    }).eq('id', id);
  }

  Future<void> archive(String id, String reason) async {
    await _db.from('patient_photos').update({'archived': true, 'archive_reason': reason.trim()}).eq('id', id);
  }
}
