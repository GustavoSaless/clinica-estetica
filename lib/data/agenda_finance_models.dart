import '../core/money.dart';

DateTime? _dt(Object? v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

class Procedure {
  const Procedure({
    this.id,
    required this.name,
    required this.defaultPriceCents,
    required this.defaultDurationMin,
    this.active = true,
  });

  final String? id;
  final String name;
  final int defaultPriceCents;
  final int defaultDurationMin;
  final bool active;

  factory Procedure.fromMap(Map<String, dynamic> m) => Procedure(
        id: m['id'] as String?,
        name: (m['name'] ?? '') as String,
        defaultPriceCents: centsFromDb(m['default_price']),
        defaultDurationMin: ((m['default_duration_min'] ?? 60) as num).toInt(),
        active: (m['active'] ?? true) as bool,
      );

  Map<String, dynamic> toWriteMap() => {
        'name': name.trim(),
        'default_price': centsToDb(defaultPriceCents),
        'default_duration_min': defaultDurationMin,
        'active': active,
      };
}

enum AppointmentStatus {
  agendado('agendado', 'Agendado'),
  confirmado('confirmado', 'Confirmado'),
  emAtendimento('em_atendimento', 'Em atendimento'),
  concluido('concluido', 'Concluído'),
  cancelado('cancelado', 'Cancelado'),
  naoCompareceu('nao_compareceu', 'Não compareceu');

  const AppointmentStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  bool get blocksTime => this != cancelado && this != naoCompareceu;
  bool get isOpen => this == agendado || this == confirmado || this == emAtendimento;

  static AppointmentStatus fromDb(Object? v) =>
      values.firstWhere((s) => s.dbValue == v, orElse: () => agendado);
}

class Appointment {
  const Appointment({
    required this.id,
    required this.patientId,
    required this.patientName,
    this.procedureId,
    required this.procedureName,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    this.notes,
    this.hasSession = false,
  });

  final String id;
  final String patientId;
  final String patientName;
  final String? procedureId;
  final String procedureName;
  final DateTime startsAt;
  final DateTime endsAt;
  final AppointmentStatus status;
  final String? notes;
  final bool hasSession;

  int get durationMin => endsAt.difference(startsAt).inMinutes;

  static const selectColumns = '*, patients(full_name), sessions(id)';

  factory Appointment.fromMap(Map<String, dynamic> m) {
    final p = m['patients'];
    final s = m['sessions'];
    return Appointment(
      id: m['id'] as String,
      patientId: m['patient_id'] as String,
      patientName: p is Map ? (p['full_name'] ?? '') as String : '',
      procedureId: m['procedure_id'] as String?,
      procedureName: (m['procedure_name'] ?? '') as String,
      startsAt: _dt(m['starts_at'])!,
      endsAt: _dt(m['ends_at'])!,
      status: AppointmentStatus.fromDb(m['status']),
      notes: m['notes'] as String?,
      hasSession: s is Map || (s is List && s.isNotEmpty),
    );
  }
}

enum PaymentMethod {
  pix('pix', 'Pix'),
  dinheiro('dinheiro', 'Dinheiro'),
  credito('credito', 'Cartão de crédito'),
  debito('debito', 'Cartão de débito'),
  outros('outros', 'Outros');

  const PaymentMethod(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static PaymentMethod? fromDb(Object? v) {
    for (final m in values) {
      if (m.dbValue == v) return m;
    }
    return null;
  }
}

class Session {
  const Session({
    this.id,
    required this.patientId,
    this.appointmentId,
    this.procedureId,
    required this.procedureName,
    required this.performedAt,
    this.region,
    this.products,
    this.professionalNotes,
    this.evolution,
    this.aftercare,
    required this.chargedCents,
    this.calcItems,
    this.createdByName,
    this.patientName,
  });

  final String? patientName;
  final String? id;
  final String patientId;
  final String? appointmentId;
  final String? procedureId;
  final String procedureName;
  final DateTime performedAt;
  final String? region;
  final String? products;
  final String? professionalNotes;
  final String? evolution;
  final String? aftercare;
  final int chargedCents;
  final List<Map<String, dynamic>>? calcItems;
  final String? createdByName;

  factory Session.fromMap(Map<String, dynamic> m) => Session(
        id: m['id'] as String?,
        patientId: m['patient_id'] as String,
        appointmentId: m['appointment_id'] as String?,
        procedureId: m['procedure_id'] as String?,
        procedureName: (m['procedure_name'] ?? '') as String,
        performedAt: _dt(m['performed_at']) ?? DateTime.now(),
        region: m['region'] as String?,
        products: m['products'] as String?,
        professionalNotes: m['professional_notes'] as String?,
        evolution: m['evolution'] as String?,
        aftercare: m['aftercare'] as String?,
        chargedCents: centsFromDb(m['amount_charged']),
        calcItems: (m['calc_items'] as List?)?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
        createdByName: m['created_by_name'] as String?,
        patientName: m['patients'] is Map ? (m['patients'] as Map)['full_name'] as String? : null,
      );

  Map<String, dynamic> toWriteMap() {
    String? t(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    return {
      'patient_id': patientId,
      'appointment_id': appointmentId,
      'procedure_id': procedureId,
      'procedure_name': procedureName.trim(),
      'performed_at': performedAt.toUtc().toIso8601String(),
      'region': t(region),
      'products': t(products),
      'professional_notes': t(professionalNotes),
      'evolution': t(evolution),
      'aftercare': t(aftercare),
      'amount_charged': centsToDb(chargedCents),
      if (calcItems != null) 'calc_items': calcItems,
    };
  }
}

class Payment {
  const Payment({
    required this.id,
    required this.sessionId,
    required this.amountCents,
    required this.method,
    required this.paidAt,
    this.notes,
    this.voided = false,
    this.voidReason,
    this.createdByName,
    this.patientName,
    this.procedureName,
  });

  final String id;
  final String sessionId;
  final int amountCents;
  final PaymentMethod method;
  final DateTime paidAt;
  final String? notes;
  final bool voided;
  final String? voidReason;
  final String? createdByName;
  final String? patientName;
  final String? procedureName;

  factory Payment.fromMap(Map<String, dynamic> m) {
    final p = m['patients'];
    final s = m['sessions'];
    return Payment(
      id: m['id'] as String,
      sessionId: m['session_id'] as String,
      amountCents: centsFromDb(m['amount']),
      method: PaymentMethod.fromDb(m['method']) ?? PaymentMethod.outros,
      paidAt: _dt(m['paid_at']) ?? DateTime.now(),
      notes: m['notes'] as String?,
      voided: (m['voided'] ?? false) as bool,
      voidReason: m['void_reason'] as String?,
      createdByName: m['created_by_name'] as String?,
      patientName: p is Map ? p['full_name'] as String? : null,
      procedureName: s is Map ? s['procedure_name'] as String? : null,
    );
  }
}

class SessionBalance {
  const SessionBalance({
    required this.sessionId,
    required this.patientId,
    required this.patientName,
    required this.procedureName,
    required this.performedAt,
    required this.chargedCents,
    required this.paidCents,
    required this.pendingCents,
  });

  final String sessionId;
  final String patientId;
  final String patientName;
  final String procedureName;
  final DateTime performedAt;
  final int chargedCents;
  final int paidCents;
  final int pendingCents;

  factory SessionBalance.fromMap(Map<String, dynamic> m) => SessionBalance(
        sessionId: m['session_id'] as String,
        patientId: m['patient_id'] as String,
        patientName: (m['patient_name'] ?? '') as String,
        procedureName: (m['procedure_name'] ?? '') as String,
        performedAt: _dt(m['performed_at']) ?? DateTime.now(),
        chargedCents: centsFromDb(m['charged']),
        paidCents: centsFromDb(m['paid']),
        pendingCents: centsFromDb(m['pending']),
      );
}

class Expense {
  const Expense({
    this.id,
    required this.description,
    this.category,
    required this.amountCents,
    required this.spentOn,
    this.method,
    this.notes,
    this.voided = false,
    this.voidReason,
    this.createdByName,
  });

  final String? id;
  final String description;
  final String? category;
  final int amountCents;
  final DateTime spentOn;
  final PaymentMethod? method;
  final String? notes;
  final bool voided;
  final String? voidReason;
  final String? createdByName;

  factory Expense.fromMap(Map<String, dynamic> m) => Expense(
        id: m['id'] as String?,
        description: (m['description'] ?? '') as String,
        category: m['category'] as String?,
        amountCents: centsFromDb(m['amount']),
        spentOn: DateTime.parse(m['spent_on'] as String),
        method: PaymentMethod.fromDb(m['method']),
        notes: m['notes'] as String?,
        voided: (m['voided'] ?? false) as bool,
        voidReason: m['void_reason'] as String?,
        createdByName: m['created_by_name'] as String?,
      );
}

class FinanceSummary {
  const FinanceSummary({
    required this.receivedCents,
    required this.chargedCents,
    required this.sessionsCount,
    required this.expensesCents,
    required this.pendingTotalCents,
    required this.pendingPeriodCents,
    required this.byMethod,
    required this.topProcedures,
  });

  final int receivedCents;
  final int chargedCents;
  final int sessionsCount;
  final int expensesCents;
  final int pendingTotalCents;
  final int pendingPeriodCents;
  final Map<PaymentMethod, int> byMethod;
  final List<({String name, int count, int totalCents})> topProcedures;

  int get profitCents => receivedCents - expensesCents;

  factory FinanceSummary.fromMap(Map<String, dynamic>? m) {
    final bm = <PaymentMethod, int>{};
    final raw = m?['by_method'];
    if (raw is Map) {
      raw.forEach((k, v) {
        final pm = PaymentMethod.fromDb(k);
        if (pm != null) bm[pm] = centsFromDb(v);
      });
    }
    final tp = <({String name, int count, int totalCents})>[];
    final rawTp = m?['top_procedures'];
    if (rawTp is List) {
      for (final e in rawTp.whereType<Map>()) {
        tp.add((
          name: (e['name'] ?? '') as String,
          count: ((e['count'] ?? 0) as num).toInt(),
          totalCents: centsFromDb(e['total']),
        ));
      }
    }
    return FinanceSummary(
      receivedCents: centsFromDb(m?['received']),
      chargedCents: centsFromDb(m?['charged']),
      sessionsCount: ((m?['sessions_count'] ?? 0) as num).toInt(),
      expensesCents: centsFromDb(m?['expenses']),
      pendingTotalCents: centsFromDb(m?['pending_total']),
      pendingPeriodCents: centsFromDb(m?['pending_period']),
      byMethod: bm,
      topProcedures: tp,
    );
  }
}

class AuditEntry {
  const AuditEntry({required this.changedAt, required this.changedByName, required this.oldData, required this.newData});
  final DateTime? changedAt;
  final String changedByName;
  final Map<String, dynamic> oldData;
  final Map<String, dynamic> newData;

  factory AuditEntry.fromMap(Map<String, dynamic> m) => AuditEntry(
        changedAt: _dt(m['changed_at']),
        changedByName: (m['changed_by_name'] ?? 'Desconhecido') as String,
        oldData: Map<String, dynamic>.from((m['old_data'] ?? {}) as Map),
        newData: Map<String, dynamic>.from((m['new_data'] ?? {}) as Map),
      );
}
