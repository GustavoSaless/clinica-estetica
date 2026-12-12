import 'package:clinica_estetica/data/photos.dart';
import 'package:flutter_test/flutter_test.dart';

PatientPhoto _p(String id, DateTime d) => PatientPhoto(id: id, patientId: 'x', storagePath: 'x/$id.jpg', takenAt: d);

void main() {
  test('uuid v4 válido para o nome do arquivo', () {
    final re = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    for (var i = 0; i < 50; i++) {
      expect(re.hasMatch(newUuid()), isTrue);
    }
  });

  test('inicial, intermediária e atual em ordem cronológica', () {
    final photos = [
      _p('c', DateTime(2026, 3, 1)),
      _p('a', DateTime(2026, 1, 1)),
      _p('e', DateTime(2026, 5, 1)),
      _p('b', DateTime(2026, 2, 1)),
      _p('d', DateTime(2026, 4, 1)),
    ];
    final t = evolutionTrio(photos);
    expect(t.first!.id, 'a');
    expect(t.middle!.id, 'c');
    expect(t.last!.id, 'e');
  });

  test('com duas fotos não há intermediária', () {
    final t = evolutionTrio([_p('a', DateTime(2026, 1, 1)), _p('b', DateTime(2026, 2, 1))]);
    expect(t.first!.id, 'a');
    expect(t.middle, isNull);
    expect(t.last!.id, 'b');
  });
}
