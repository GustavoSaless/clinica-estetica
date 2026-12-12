import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';
import 'navigation.dart';
import 'patient_record_page.dart';

/// Cadastro (patient == null) ou edição de dados pessoais.
class PatientFormPage extends StatefulWidget {
  const PatientFormPage({super.key, this.patient, this.returnOnCreate = false});
  final Patient? patient;

  /// Usado pela agenda/atendimento: devolve a paciente criada em vez de abrir o prontuário.
  final bool returnOnCreate;

  @override
  State<PatientFormPage> createState() => _PatientFormPageState();
}

class _PatientFormPageState extends State<PatientFormPage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.patient?.fullName);
  late final _birth = TextEditingController(
      text: widget.patient?.birthDate == null ? '' : formatDate(widget.patient!.birthDate));
  late final _cpf = TextEditingController(text: formatCpf(widget.patient?.cpf));
  late final _phone = TextEditingController(text: formatPhone(widget.patient?.phone));
  late final _whats = TextEditingController(text: formatPhone(widget.patient?.whatsapp));
  late final _email = TextEditingController(text: widget.patient?.email);
  late final _address = TextEditingController(text: widget.patient?.address);
  bool _sameAsPhone = false;
  bool _saving = false;
  bool _dirty = false;

  bool get _isEdit => widget.patient != null;

  @override
  void initState() {
    super.initState();
    final p = widget.patient;
    _sameAsPhone = p != null && p.phone != null && p.phone == p.whatsapp;
  }

  @override
  void dispose() {
    for (final c in [_name, _birth, _cpf, _phone, _whats, _email, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _validateBirth(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final d = parseBrDate(v);
    if (d == null) return 'Data inválida (dd/mm/aaaa)';
    if (d.isAfter(DateTime.now()) || d.year < 1900) return 'Data fora do intervalo';
    return null;
  }

  String? _validatePhone(String? v) {
    final d = digitsOnly(v);
    if (d.isEmpty) return null;
    return (d.length == 10 || d.length == 11) ? null : 'Telefone incompleto';
  }

  Future<void> _pickBirth() async {
    final initial = parseBrDate(_birth.text) ?? DateTime(1990);
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
    if (d != null && mounted) {
      setState(() {
        _birth.text = formatDate(d);
        _dirty = true;
      });
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final data = Patient(
      fullName: _name.text,
      birthDate: parseBrDate(_birth.text),
      cpf: _cpf.text,
      phone: _phone.text,
      whatsapp: _sameAsPhone ? _phone.text : _whats.text,
      email: _email.text,
      address: _address.text,
    );
    try {
      const repo = PatientRepository();
      if (_isEdit) {
        final updated = await repo.update(widget.patient!.id!, data);
        if (!mounted) return;
        showSnack(context, 'Dados atualizados.');
        Navigator.pop(context, updated);
      } else {
        final created = await repo.create(data);
        if (!mounted) return;
        if (widget.returnOnCreate) {
          showSnack(context, 'Paciente cadastrada. A ficha de anamnese já está disponível no prontuário.');
          Navigator.pop(context, created);
          return;
        }
        showSnack(context, 'Paciente cadastrada. Preencha a ficha de anamnese.');
        Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (_) => PatientRecordPage(patientId: created.id!, initialTab: RecordTabs.anamnesis),
        ));
      }
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await confirmDialog(context,
            title: 'Descartar alterações?',
            message: 'Os dados digitados ainda não foram salvos.',
            confirmLabel: 'Descartar');
        if (leave && context.mounted) {
          setState(() => _dirty = false);
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppColors.background,
          surfaceTintColor: Colors.transparent,
          title: Text(_isEdit ? 'Editar dados pessoais' : 'Nova paciente'),
        ),
        body: Form(
          key: _form,
          onChanged: () {
            if (!_dirty) setState(() => _dirty = true);
          },
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              ContentWidth(
                maxWidth: 720,
                child: SectionCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    TextFormField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Nome completo *'),
                      validator: (v) => (v == null || v.trim().length < 3) ? 'Informe o nome completo' : null,
                    ),
                    const SizedBox(height: 14),
                    _row([
                      TextFormField(
                        controller: _birth,
                        keyboardType: TextInputType.datetime,
                        inputFormatters: [dateInputFormatter],
                        decoration: InputDecoration(
                          labelText: 'Data de nascimento',
                          hintText: 'dd/mm/aaaa',
                          suffixIcon: IconButton(
                              tooltip: 'Calendário',
                              icon: const Icon(Icons.calendar_today_outlined, size: 20),
                              onPressed: _pickBirth),
                        ),
                        validator: _validateBirth,
                      ),
                      TextFormField(
                        controller: _cpf,
                        keyboardType: TextInputType.number,
                        inputFormatters: [cpfInputFormatter],
                        decoration: const InputDecoration(labelText: 'CPF'),
                        validator: (v) =>
                            digitsOnly(v).isEmpty || isValidCpf(v!) ? null : 'CPF inválido',
                      ),
                    ]),
                    const SizedBox(height: 14),
                    _row([
                      TextFormField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [PhoneInputFormatter()],
                        decoration: const InputDecoration(labelText: 'Telefone'),
                        validator: _validatePhone,
                      ),
                      TextFormField(
                        controller: _whats,
                        enabled: !_sameAsPhone,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [PhoneInputFormatter()],
                        decoration: const InputDecoration(labelText: 'WhatsApp'),
                        validator: _sameAsPhone ? null : _validatePhone,
                      ),
                    ]),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _sameAsPhone,
                      onChanged: (v) => setState(() {
                        _sameAsPhone = v ?? false;
                        _dirty = true;
                      }),
                      title: const Text('WhatsApp é o mesmo número do telefone'),
                    ),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'E-mail'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty || isValidEmail(v)) ? null : 'E-mail inválido',
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _address,
                      minLines: 2,
                      maxLines: 3,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(labelText: 'Endereço'),
                    ),
                    const SizedBox(height: 22),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 18, height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.check),
                      label: Text(_isEdit ? 'Salvar alterações' : (widget.returnOnCreate ? 'Cadastrar paciente' : 'Cadastrar e abrir anamnese')),
                    ),
                    if (!_isEdit) ...[
                      const SizedBox(height: 10),
                      const Text(
                        'A data de cadastro é registrada automaticamente.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                      ),
                    ],
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(List<Widget> children) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 520) {
        return Column(children: [children[0], const SizedBox(height: 14), children[1]]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: children[0]),
        const SizedBox(width: 14),
        Expanded(child: children[1]),
      ]);
    });
  }
}
