import 'package:supabase_flutter/supabase_flutter.dart';

import 'anamnesis_template.dart';
import 'models.dart';

SupabaseClient get _db => Supabase.instance.client;

class AuthRepository {
  const AuthRepository();

  Future<void> signIn(String email, String password) async {
    await _db.auth.signInWithPassword(email: email.trim(), password: password);
  }

  Future<void> signOut() => _db.auth.signOut();

  Future<StaffProfile?> currentProfile() async {
    final user = _db.auth.currentUser;
    if (user == null) return null;
    final row = await _db.from('profiles').select().eq('id', user.id).maybeSingle();
    return row == null ? null : StaffProfile.fromMap(row);
  }

  Future<void> updateDisplayName(String name) async {
    final user = _db.auth.currentUser;
    if (user == null) return;
    await _db.from('profiles').update({'display_name': name.trim()}).eq('id', user.id);
  }

  Future<void> changePassword(String newPassword) async {
    await _db.auth.updateUser(UserAttributes(password: newPassword));
  }

  /// Confirma a senha do usuário logado (para dados restritos).
  Future<bool> reauthenticate(String password) async {
    final email = _db.auth.currentUser?.email;
    if (email == null) return false;
    try {
      await _db.auth.signInWithPassword(email: email, password: password);
      return true;
    } on AuthException {
      return false;
    }
  }
}

class PatientRepository {
  const PatientRepository();

  Future<List<Patient>> recent({int limit = 30}) async {
    final rows = await _db
        .from('patients')
        .select()
        .order('created_at', ascending: false)
        .limit(limit);
    return rows.map(Patient.fromMap).toList();
  }

  Future<List<Patient>> searchByName(String q) async {
    if (q.trim().isEmpty) return recent();
    final rows = await _db.rpc('search_patients', params: {'q': q.trim()});
    return (rows as List).map((r) => Patient.fromMap(r as Map<String, dynamic>)).toList();
  }

  Future<List<Patient>> searchByDocument(String q) async {
    final rows = await _db.rpc('search_patients_by_document', params: {'q': q});
    return (rows as List).map((r) => Patient.fromMap(r as Map<String, dynamic>)).toList();
  }

  Future<Patient> getById(String id) async {
    final row = await _db.from('patients').select().eq('id', id).single();
    return Patient.fromMap(row);
  }

  Future<Patient> create(Patient p) async {
    final row = await _db.from('patients').insert(p.toWriteMap()).select().single();
    return Patient.fromMap(row);
  }

  Future<Patient> update(String id, Patient p) async {
    final row =
        await _db.from('patients').update(p.toWriteMap()).eq('id', id).select().single();
    return Patient.fromMap(row);
  }

  Future<DashboardStats> stats() async {
    final res = await _db.rpc('dashboard_stats');
    return DashboardStats.fromMap(res as Map<String, dynamic>?);
  }
}

class AnamnesisRepository {
  const AnamnesisRepository();

  Future<Anamnesis> getByPatient(String patientId) async {
    final row =
        await _db.from('anamneses').select().eq('patient_id', patientId).single();
    return Anamnesis.fromMap(row);
  }

  Future<Anamnesis> save({
    required String id,
    required Map<int, AnamnesisAnswer> answers,
    required String? notes,
    bool finalize = false,
  }) async {
    final trimmedNotes = notes?.trim() ?? '';
    final row = await _db
        .from('anamneses')
        .update({
          'answers': answersToJson(answers),
          'notes': trimmedNotes.isEmpty ? null : trimmedNotes,
          if (finalize) 'status': AnamnesisStatus.finalizada.dbValue,
        })
        .eq('id', id)
        .select()
        .single();
    return Anamnesis.fromMap(row);
  }

  Future<List<AnamnesisVersion>> versions(String anamnesisId) async {
    final rows = await _db
        .from('anamnesis_versions')
        .select()
        .eq('anamnesis_id', anamnesisId)
        .order('version_number', ascending: false);
    return rows.map(AnamnesisVersion.fromMap).toList();
  }

  Future<List<DraftAnamnesisItem>> drafts({int limit = 5}) async {
    final rows = await _db
        .from('anamneses')
        .select('patient_id, updated_at, patients(full_name)')
        .eq('status', AnamnesisStatus.rascunho.dbValue)
        .order('updated_at', ascending: false)
        .limit(limit);
    return rows.map((r) {
      final p = r['patients'];
      return DraftAnamnesisItem(
        patientId: r['patient_id'] as String,
        patientName: p is Map ? (p['full_name'] ?? '') as String : '',
        updatedAt: DateTime.tryParse('${r['updated_at']}'),
      );
    }).toList();
  }
}

class NotesRepository {
  const NotesRepository();

  Future<List<PatientNote>> list(String patientId) async {
    final rows = await _db
        .from('patient_notes')
        .select()
        .eq('patient_id', patientId)
        .order('created_at', ascending: false);
    return rows.map(PatientNote.fromMap).toList();
  }

  Future<void> add(String patientId, String content) async {
    await _db
        .from('patient_notes')
        .insert({'patient_id': patientId, 'content': content.trim()});
  }

  Future<void> update(String noteId, String content) async {
    await _db.from('patient_notes').update({'content': content.trim()}).eq('id', noteId);
  }
}

class EventsRepository {
  const EventsRepository();

  Future<List<PatientEvent>> list(String patientId) async {
    final rows = await _db
        .from('patient_events')
        .select()
        .eq('patient_id', patientId)
        .order('occurred_at', ascending: false)
        .limit(300);
    return rows.map(PatientEvent.fromMap).toList();
  }
}
