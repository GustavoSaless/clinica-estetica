import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/env.dart';
import '../../core/formatters.dart';
import '../../data/anamnesis_template.dart';
import '../../data/models.dart';

pw.ThemeData? _cachedTheme;

Future<pw.ThemeData> _theme() async {
  if (_cachedTheme != null) return _cachedTheme!;
  try {
    _cachedTheme = pw.ThemeData.withFont(
      base: await PdfGoogleFonts.interRegular(),
      bold: await PdfGoogleFonts.interBold(),
    );
  } catch (_) {
    // Sem internet: fonte padrão (cobre acentos do português).
    _cachedTheme = pw.ThemeData.base();
  }
  return _cachedTheme!;
}

const _accent = PdfColor.fromInt(0xFF8E5F6B);
const _muted = PdfColor.fromInt(0xFF8A7F82);
const _line = PdfColor.fromInt(0xFFE5DCD8);

Future<Uint8List> buildAnamnesisPdf(Patient p, Anamnesis a, [PdfPageFormat format = PdfPageFormat.a4]) async {
  final doc = pw.Document(title: 'Anamnese — ${p.fullName}', author: Env.clinicName);
  final theme = await _theme();

  pw.Widget cell(String text, {bool bold = false, PdfColor? color}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: pw.Text(text,
            style: pw.TextStyle(fontSize: 9.5, fontWeight: bold ? pw.FontWeight.bold : null, color: color)),
      );

  final rows = <pw.TableRow>[
    pw.TableRow(
      decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF3E9EB)),
      children: [cell('Nº', bold: true), cell('Pergunta', bold: true), cell('Resposta', bold: true), cell('Especificação', bold: true)],
    ),
    for (final q in anamnesisQuestions)
      pw.TableRow(children: [
        cell('${q.number}'),
        cell(q.text),
        cell(a.answers[q.number]?.choice?.label ?? '—',
            bold: a.answers[q.number]?.choice == AnswerChoice.sim),
        cell(() {
          final d = a.answers[q.number]?.detail.trim() ?? '';
          if (q.detailLabel == null) return '';
          return d.isEmpty ? '${q.detailLabel}: —' : '${q.detailLabel}: $d';
        }()),
      ]),
  ];

  pw.Widget info(String label, String value) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 3),
        child: pw.RichText(
          text: pw.TextSpan(children: [
            pw.TextSpan(text: '$label: ', style: const pw.TextStyle(color: _muted, fontSize: 10)),
            pw.TextSpan(text: value, style: const pw.TextStyle(fontSize: 10)),
          ]),
        ),
      );

  pw.Widget signature(String label) => pw.Expanded(
        child: pw.Column(children: [
          pw.SizedBox(height: 36),
          pw.Container(height: 0.7, color: PdfColors.grey600),
          pw.SizedBox(height: 4),
          pw.Text(label, style: const pw.TextStyle(fontSize: 9, color: _muted)),
        ]),
      );

  doc.addPage(pw.MultiPage(
    pageFormat: format,
    theme: theme,
    margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 30),
    header: (ctx) => pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 8),
      margin: const pw.EdgeInsets.only(bottom: 12),
      decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _accent, width: 1))),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text(Env.clinicName, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _accent)),
        pw.Text('Ficha de Anamnese', style: const pw.TextStyle(fontSize: 11, color: _muted)),
      ]),
    ),
    footer: (ctx) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Text('Documento confidencial — dados de saúde (LGPD)', style: const pw.TextStyle(fontSize: 8, color: _muted)),
      pw.Text('Página ${ctx.pageNumber} de ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: _muted)),
    ]),
    build: (ctx) => [
      pw.Text(p.fullName, style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 8),
      info('Data de nascimento',
          p.birthDate == null ? '—' : '${formatDate(p.birthDate)} (${p.age} anos)'),
      info('CPF', p.cpf == null ? '—' : formatCpf(p.cpf)),
      info('Situação da ficha', a.status.label),
      if (a.finalizedAt != null) info('Finalizada em', formatDateTime(a.finalizedAt)),
      if (a.status == AnamnesisStatus.atualizada) info('Última atualização', formatDateTime(a.updatedAt)),
      info('Emitido em', formatDateTime(DateTime.now())),
      pw.SizedBox(height: 12),
      pw.Table(
        border: const pw.TableBorder(
          horizontalInside: pw.BorderSide(color: _line, width: 0.6),
          top: pw.BorderSide(color: _line, width: 0.6),
          bottom: pw.BorderSide(color: _line, width: 0.6),
        ),
        columnWidths: const {
          0: pw.FixedColumnWidth(24),
          1: pw.FlexColumnWidth(3.2),
          2: pw.FixedColumnWidth(58),
          3: pw.FlexColumnWidth(2.4),
        },
        children: rows,
      ),
      pw.SizedBox(height: 14),
      pw.Text('Observações da profissional', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
      pw.SizedBox(height: 4),
      pw.Text((a.notes ?? '').trim().isEmpty ? '—' : a.notes!.trim(), style: const pw.TextStyle(fontSize: 10)),
      pw.SizedBox(height: 14),
      pw.Text(
        'Declaro que as informações acima são verdadeiras e que fui orientada sobre a importância '
        'de comunicar qualquer alteração no meu estado de saúde.',
        style: const pw.TextStyle(fontSize: 9, color: _muted),
      ),
      pw.SizedBox(height: 8),
      pw.Row(children: [
        signature('Assinatura da paciente'),
        pw.SizedBox(width: 30),
        signature('Profissional responsável'),
      ]),
    ],
  ));

  return doc.save();
}
