import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

import '../core/formatters.dart';
import '../core/money.dart';
import 'agenda_finance_models.dart';

SupabaseClient get _db => Supabase.instance.client;

String _utc(DateTime d) => d.toUtc().toIso8601String();

class ProceduresRepository {
  const ProceduresRepository();

  Future<List<Procedure>> list({bool activeOnly = true}) async {
    var q = _db.from('procedures').select();
    if (activeOnly) q = q.eq('active', true);
    final rows = await q.order('name');
    return rows.map(Procedure.fromMap).toList();
  }

  Future<Procedure> save(Procedure p) async {
    final row = p.id == null
        ? await _db.from('procedures').insert(p.toWriteMap()).select().single()
        : await _db.from('procedures').update(p.toWriteMap()).eq('id', p.id!).select().single();
    return Procedure.fromMap(row);
  }
}

class AppointmentsRepository {
  const AppointmentsRepository();

  /// Agendamentos que começam em [from, to).
  Future<List<Appointment>> range(DateTime from, DateTime to) async {
    final rows = await _db
        .from('appointments')
        .select(Appointment.selectColumns)
        .gte('starts_at', _utc(from))
        .lt('starts_at', _utc(to))
        .order('starts_at');
    return rows.map(Appointment.fromMap).toList();
  }

  Future<List<Appointment>> upcoming({int limit = 6}) async {
    final rows = await _db
        .from('appointments')
        .select(Appointment.selectColumns)
        .gte('ends_at', _utc(DateTime.now()))
        .inFilter('status', ['agendado', 'confirmado', 'em_atendimento'])
        .order('starts_at')
        .limit(limit);
    return rows.map(Appointment.fromMap).toList();
  }

  Future<List<Appointment>> byPatient(String patientId) async {
    final rows = await _db
        .from('appointments')
        .select(Appointment.selectColumns)
        .eq('patient_id', patientId)
        .order('starts_at', ascending: false);
    return rows.map(Appointment.fromMap).toList();
  }

  Future<Appointment> get(String id) async {
    final row = await _db.from('appointments').select(Appointment.selectColumns).eq('id', id).single();
    return Appointment.fromMap(row);
  }

  Future<Appointment> create({
    required String patientId,
    String? procedureId,
    required String procedureName,
    required DateTime startsAt,
    required int durationMin,
    String? notes,
  }) async {
    final row = await _db
        .from('appointments')
        .insert({
          'patient_id': patientId,
          'procedure_id': procedureId,
          'procedure_name': procedureName.trim(),
          'starts_at': _utc(startsAt),
          'ends_at': _utc(startsAt.add(Duration(minutes: durationMin))),
          'notes': nullIfBlank(notes),
        })
        .select(Appointment.selectColumns)
        .single();
    return Appointment.fromMap(row);
  }

  Future<Appointment> update(
    String id, {
    String? procedureId,
    required String procedureName,
    required DateTime startsAt,
    required int durationMin,
    String? notes,
  }) async {
    final row = await _db
        .from('appointments')
        .update({
          'procedure_id': procedureId,
          'procedure_name': procedureName.trim(),
          'starts_at': _utc(startsAt),
          'ends_at': _utc(startsAt.add(Duration(minutes: durationMin))),
          'notes': nullIfBlank(notes),
        })
        .eq('id', id)
        .select(Appointment.selectColumns)
        .single();
    return Appointment.fromMap(row);
  }

  Future<void> setStatus(String id, AppointmentStatus status) async {
    await _db.from('appointments').update({'status': status.dbValue}).eq('id', id);
  }
}

class SessionsRepository {
  const SessionsRepository();

  Future<List<Session>> byPatient(String patientId) async {
    final rows = await _db
        .from('sessions')
        .select()
        .eq('patient_id', patientId)
        .order('performed_at', ascending: false);
    return rows.map(Session.fromMap).toList();
  }

  Future<List<Session>> recent({int limit = 6}) async {
    final rows = await _db
        .from('sessions')
        .select('*, patients(full_name)')
        .order('performed_at', ascending: false)
        .limit(limit);
    return rows.map(Session.fromMap).toList();
  }

  Future<Session> get(String id) async {
    final row = await _db.from('sessions').select().eq('id', id).single();
    return Session.fromMap(row);
  }

  /// Cria o atendimento e, se informado, o primeiro pagamento.
  Future<Session> create(Session s, {int initialPaymentCents = 0, PaymentMethod? method}) async {
    final row = await _db.from('sessions').insert(s.toWriteMap()).select().single();
    final created = Session.fromMap(row);
    if (initialPaymentCents > 0 && method != null) {
      await addPayment(sessionId: created.id!, patientId: created.patientId, amountCents: initialPaymentCents, method: method);
    }
    return created;
  }

  Future<Session> update(String id, Session s) async {
    final map = s.toWriteMap()..remove('patient_id');
    final row = await _db.from('sessions').update(map).eq('id', id).select().single();
    return Session.fromMap(row);
  }

  Future<SessionBalance> balance(String sessionId) async {
    final row = await _db.from('session_balances').select().eq('session_id', sessionId).single();
    return SessionBalance.fromMap(row);
  }

  Future<List<SessionBalance>> balancesByPatient(String patientId) async {
    final rows = await _db
        .from('session_balances')
        .select()
        .eq('patient_id', patientId)
        .order('performed_at', ascending: false);
    return rows.map(SessionBalance.fromMap).toList();
  }

  Future<List<Payment>> payments(String sessionId) async {
    final rows = await _db.from('payments').select().eq('session_id', sessionId).order('paid_at');
    return rows.map(Payment.fromMap).toList();
  }

  Future<List<Payment>> paymentsByPatient(String patientId) async {
    final rows = await _db
        .from('payments')
        .select('*, sessions(procedure_name)')
        .eq('patient_id', patientId)
        .order('paid_at', ascending: false);
    return rows.map(Payment.fromMap).toList();
  }

  Future<void> addPayment({
    required String sessionId,
    required String patientId,
    required int amountCents,
    required PaymentMethod method,
    DateTime? paidAt,
    String? notes,
  }) async {
    await _db.from('payments').insert({
      'session_id': sessionId,
      'patient_id': patientId,
      'amount': centsToDb(amountCents),
      'method': method.dbValue,
      if (paidAt != null) 'paid_at': _utc(paidAt),
      'notes': nullIfBlank(notes),
    });
  }

  Future<void> voidPayment(String paymentId, String reason) async {
    await _db.from('payments').update({'voided': true, 'void_reason': reason.trim()}).eq('id', paymentId);
  }

  Future<List<AuditEntry>> history(String sessionId) async {
    final rows = await _db
        .from('audit_log')
        .select()
        .eq('table_name', 'sessions')
        .eq('row_id', sessionId)
        .order('changed_at', ascending: false);
    return rows.map(AuditEntry.fromMap).toList();
  }
}

class FinanceRepository {
  const FinanceRepository();

  Future<FinanceSummary> summary(DateTime from, DateTime to) async {
    final res = await _db.rpc('finance_summary', params: {'p_from': isoDate(from), 'p_to': isoDate(to)});
    return FinanceSummary.fromMap(res as Map<String, dynamic>?);
  }

  Future<List<Payment>> payments(DateTime from, DateTime to) async {
    final rows = await _db
        .from('payments')
        .select('*, patients(full_name), sessions(procedure_name)')
        .gte('paid_at', _utc(from))
        .lt('paid_at', _utc(to.add(const Duration(days: 1))))
        .order('paid_at', ascending: false)
        .limit(300);
    return rows.map(Payment.fromMap).toList();
  }

  Future<List<SessionBalance>> pending() async {
    final rows = await _db
        .from('session_balances')
        .select()
        .gt('pending', 0)
        .order('performed_at', ascending: false)
        .limit(300);
    return rows.map(SessionBalance.fromMap).toList();
  }

  Future<List<Expense>> expenses(DateTime from, DateTime to) async {
    final rows = await _db
        .from('expenses')
        .select()
        .gte('spent_on', isoDate(from))
        .lte('spent_on', isoDate(to))
        .order('spent_on', ascending: false)
        .limit(300);
    return rows.map(Expense.fromMap).toList();
  }

  Future<void> addExpense(Expense e) async {
    await _db.from('expenses').insert({
      'description': e.description.trim(),
      'category': nullIfBlank(e.category),
      'amount': centsToDb(e.amountCents),
      'spent_on': isoDate(e.spentOn),
      'method': e.method?.dbValue,
      'notes': nullIfBlank(e.notes),
    });
  }

  Future<void> voidExpense(String id, String reason) async {
    await _db.from('expenses').update({'voided': true, 'void_reason': reason.trim()}).eq('id', id);
  }
}
