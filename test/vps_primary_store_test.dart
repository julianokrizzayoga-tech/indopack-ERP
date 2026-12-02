import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/vps_sync_client.dart';

void main() {
  tearDown(() {
    VpsSyncClient.fetchObjectRunner = null;
    VpsSyncClient.connectionProbeRunner = null;
  });

  test(
    'probe VPS memastikan backend memakai PostgreSQL sebelum online',
    () async {
      final endpointDipanggil = <String>[];
      VpsSyncClient.fetchObjectRunner = (endpoint) async {
        endpointDipanggil.add(endpoint);
        return switch (endpoint) {
          'health' => {'storage': 'postgresql-drizzle-multiworker'},
          'me' => {'role': 'admin'},
          _ => <String, dynamic>{},
        };
      };

      await VpsSyncClient.probeConnection();

      expect(endpointDipanggil, ['health', 'me']);
    },
  );

  test('probe menolak VPS yang masih memakai SQLite fallback', () async {
    VpsSyncClient.fetchObjectRunner = (endpoint) async => {
      'storage': 'sqlite-prepared-statement',
    };

    await expectLater(
      VpsSyncClient.probeConnection(),
      throwsA(isA<StateError>()),
    );
  });
}
