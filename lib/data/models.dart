import '../core/formatters.dart';
import '../core/money.dart';
import 'anamnesis_template.dart';

DateTime? _dt(Object? v) => v == null ? null : DateTime.tryParse(v.toString());

class StaffProfile {
  const StaffProfile({required this.id, required this.displayName, required this.active});
  final String id;
  final String displayName;
  final bool active;

  factory StaffProfile.fromMap(Map<String, dynamic> m) => StaffProfile(
        id: m['id'] as String,
        displayName: (m['display_name'] ?? '') as String,
        active: (m['active'] ?? false) as bool,
      );
}

class Patient {
  const Patient({
    this.id,
    required this.fullName,
    this.birthDate,
    this.cpf,
    this.phone,
    this.whatsapp,
    this.email,
    this.address,
    this.createdAt,
  });

  final String? id;
  final String fullName;
  final DateTime? birthDate;
  final String? cpf;
  final String? phone;
  final String? whatsapp;
  final String? email;
  final String? address;
  final DateTime? createdAt;

  int? get age => ageFrom(birthDate);

  factory Patient.fromMap(Map<String, dynamic> m) => Patient(
        id: m['id'] as String?,
        fullName: (m['full_name'] ?? '') as String,
        birthDate: _dt(m['birth_date']),
        cpf: m['cpf'] as String?,
        phone: m['phone'] as String?,
        whatsapp: m['whatsapp'] as String?,
        email: m['email'] as String?,
        address: m['address'] as String?,
        createdAt: _dt(m['created_at']),
      );

  /// Somente campos editáveis; o banco cuida de id/datas/autor.
  Map<String, dynamic> toWriteMap() {
    String? digits(String? v) {
      final d = digitsOnly(v);
      return d.isEmpty ? null : d;
    }

    return {
      'full_name': fullName.trim().replaceAll(RegExp(r'\s+'), ' '),
      'birth_date': birthDate == null ? null : isoDate(birthDate!),
      'cpf': digits(cpf),
      'phone': digits(phone),
      'whatsapp': digits(whatsapp),
      'email': nullIfBlank(email)?.toLowerCase(),
      'address': nullIfBlank(address),
    };
  }
}

enum AnamnesisStatus {
  rascunho('rascunho', 'Rascunho'),
  finalizada('finalizada', 'Finalizada'),
  atualizada('atualizada', 'Atualizada');

  const AnamnesisStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static AnamnesisStatus fromDb(Object? v) =>
      values.firstWhere((s) => s.dbValue == v, orElse: () => rascunho);
}

class Anamnesis {
  const Anamnesis({
    required this.id,
    required this.patientId,
    required this.status,
    required this.answers,
    this.notes,
    this.finalizedAt,
    this.updatedAt,
    this.createdAt,
  });

  final String id;
  final String patientId;
  final AnamnesisStatus status;
  final Map<int, AnamnesisAnswer> answers;
  final String? notes;
  final DateTime? finalizedAt;
  final DateTime? updatedAt;
  final DateTime? createdAt;

  bool get isDraft => status == AnamnesisStatus.rascunho;
  int get answeredCount =>
      answers.values.where((a) => a.choice != null).length;

  factory Anamnesis.fromMap(Map<String, dynamic> m) => Anamnesis(
        id: m['id'] as String,
        patientId: m['patient_id'] as String,
        status: AnamnesisStatus.fromDb(m['status']),
        answers: parseAnswers(m['answers']),
        notes: m['notes'] as String?,
        finalizedAt: _dt(m['finalized_at']),
        updatedAt: _dt(m['updated_at']),
        createdAt: _dt(m['created_at']),
      );
}

class AnamnesisVersion {
  const AnamnesisVersion({
    required this.versionNumber,
    required this.changedAt,
    required this.changedByName,
    required this.previousStatus,
    required this.newStatus,
    required this.previousAnswers,
    required this.newAnswers,
    this.previousNotes,
    this.newNotes,
  });

  final int versionNumber;
  final DateTime? changedAt;
  final String changedByName;
  final AnamnesisStatus? previousStatus;
  final AnamnesisStatus newStatus;
  final Map<int, AnamnesisAnswer> previousAnswers;
  final Map<int, AnamnesisAnswer> newAnswers;
  final String? previousNotes;
  final String? newNotes;

  List<AnswerChange> get changes => diffAnamnesis(
        before: previousAnswers,
        after: newAnswers,
        notesBefore: previousNotes,
        notesAfter: newNotes,
      );

  factory AnamnesisVersion.fromMap(Map<String, dynamic> m) => AnamnesisVersion(
        versionNumber: (m['version_number'] as num).toInt(),
        changedAt: _dt(m['changed_at']),
        changedByName: (m['changed_by_name'] ?? 'Desconhecido') as String,
        previousStatus: m['previous_status'] == null
            ? null
            : AnamnesisStatus.fromDb(m['previous_status']),
        newStatus: AnamnesisStatus.fromDb(m['new_status']),
        previousAnswers: parseAnswers(m['previous_answers']),
        newAnswers: parseAnswers(m['new_answers']),
        previousNotes: m['previous_notes'] as String?,
        newNotes: m['new_notes'] as String?,
      );
}

class PatientNote {
  const PatientNote({
    required this.id,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    required this.createdByName,
  });

  final String id;
  final String content;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String createdByName;

  bool get wasEdited =>
      createdAt != null &&
      updatedAt != null &&
      updatedAt!.difference(createdAt!).inSeconds > 2;

  factory PatientNote.fromMap(Map<String, dynamic> m) => PatientNote(
        id: m['id'] as String,
        content: (m['content'] ?? '') as String,
        createdAt: _dt(m['created_at']),
        updatedAt: _dt(m['updated_at']),
        createdByName: (m['created_by_name'] ?? '') as String,
      );
}

class PatientEvent {
  const PatientEvent({
    required this.kind,
    required this.title,
    required this.occurredAt,
    this.description,
    this.actorName,
  });

  final String kind;
  final String title;
  final DateTime? occurredAt;
  final String? description;
  final String? actorName;

  factory PatientEvent.fromMap(Map<String, dynamic> m) => PatientEvent(
        kind: (m['kind'] ?? '') as String,
        title: (m['title'] ?? '') as String,
        occurredAt: _dt(m['occurred_at']),
        description: m['description'] as String?,
        actorName: m['actor_name'] as String?,
      );
}

class DashboardStats {
  const DashboardStats({
    required this.totalPatients,
    required this.patientsThisMonth,
    required this.anamnesesDraft,
    required this.anamnesesDone,
    this.appointmentsToday = 0,
    this.sessionsToday = 0,
    this.receivedTodayCents = 0,
    this.receivedMonthCents = 0,
    this.pendingTotalCents = 0,
  });

  final int totalPatients;
  final int patientsThisMonth;
  final int anamnesesDraft;
  final int anamnesesDone;
  final int appointmentsToday;
  final int sessionsToday;
  final int receivedTodayCents;
  final int receivedMonthCents;
  final int pendingTotalCents;

  factory DashboardStats.fromMap(Map<String, dynamic>? m) {
    int n(String k) => ((m?[k] ?? 0) as num).toInt();
    return DashboardStats(
      totalPatients: n('total_patients'),
      patientsThisMonth: n('patients_this_month'),
      anamnesesDraft: n('anamneses_draft'),
      anamnesesDone: n('anamneses_done'),
      appointmentsToday: n('appointments_today'),
      sessionsToday: n('sessions_today'),
      receivedTodayCents: centsFromDb(m?['received_today']),
      receivedMonthCents: centsFromDb(m?['received_month']),
      pendingTotalCents: centsFromDb(m?['pending_total']),
    );
  }
}

class DraftAnamnesisItem {
  const DraftAnamnesisItem({required this.patientId, required this.patientName, this.updatedAt});
  final String patientId;
  final String patientName;
  final DateTime? updatedAt;
}
