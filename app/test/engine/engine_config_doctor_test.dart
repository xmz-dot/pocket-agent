import 'package:dsh_app/state/engine_config_doctor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('offFalseLines finds false keys under reasoningEfforts only', () {
    const text = '''
providers:
  agnes:
    models:
      - id: a
        reasoningEfforts:
          false: null
          high: high
        compat:
          supportsDeveloperRole: false
      - id: b
        reasoningEfforts:
          'false': null
''';
    expect(offFalseLines(text), [6, 12]);
  });

  test('repairOffFalse restores quoted off keys without touching other false values', () {
    const text = '''        reasoningEfforts:
          false: null
          high: high
        compat:
          supportsDeveloperRole: false
''';
    expect(
      repairOffFalse(text),
      '''        reasoningEfforts:
          'off': null
          high: high
        compat:
          supportsDeveloperRole: false
''',
    );
    expect(repairOffFalse('supportsDeveloperRole: false\n'), isNull);
  });
}
