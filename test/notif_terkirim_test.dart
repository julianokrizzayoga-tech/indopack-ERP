import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/alert_service.dart';
import 'package:gudangku/core/notif_terkirim.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  AlertNotification alert(String id, {String jenis = JenisAlert.stok}) =>
      AlertNotification(id: id, jenis: jenis, title: id, body: '', timestamp: DateTime(2026, 11, 5));

  test('tiap peringatan sekali sehari, besoknya boleh lagi', () async {
    final a = [alert('A')];
    expect((await ambilNotifBaru(a, JenisAlert.bawaan, '2026-11-05')).length, 1);
    expect(await ambilNotifBaru(a, JenisAlert.bawaan, '2026-11-05'), isEmpty, reason: 'app dan latar tidak dobel');
    expect((await ambilNotifBaru([alert('A'), alert('B')], JenisAlert.bawaan, '2026-11-05')).map((x) => x.id), ['B']);
    expect((await ambilNotifBaru(a, JenisAlert.bawaan, '2026-11-06')).length, 1);
  });

  test('saklar mati tidak dikirim, dan salinannya terbaca pekerja latar', () async {
    expect(await muatSaklarNotif(), JenisAlert.bawaan, reason: 'belum pernah diatur');
    await simpanSaklarNotif({...JenisAlert.bawaan, JenisAlert.stok: false});
    final saklar = await muatSaklarNotif();
    expect(await ambilNotifBaru([alert('A')], saklar, '2026-11-05'), isEmpty);
    expect((await ambilNotifBaru([alert('B', jenis: JenisAlert.dp)], saklar, '2026-11-05')).length, 1);
  });

  test('server dicek paling sering tiap 12 jam', () async {
    final t = DateTime(2026, 11, 5, 8);
    expect(await waktunyaCekAwan(t), isTrue);
    expect(await waktunyaCekAwan(t.add(const Duration(hours: 11, minutes: 59))), isFalse);
    expect(await waktunyaCekAwan(t.add(const Duration(hours: 12))), isTrue);
  });
}
