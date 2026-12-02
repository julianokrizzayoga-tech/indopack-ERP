import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/vps_sync_client.dart';

void main() {
  test('build rilis tidak mengaktifkan endpoint staging secara default', () {
    expect(VpsSyncClient.stagingRoutesEnabled, isFalse);
  });
}
