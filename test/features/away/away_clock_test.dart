import 'package:bounce_ball/features/away/domain/away_clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const hour = 3600000;

  test('sin hora guardada no paga', () {
    expect(awayElapsed(null, 100 * hour), Duration.zero);
  });

  test('cuenta lo que pasó en el reloj', () {
    expect(awayElapsed(100 * hour, 102 * hour), const Duration(hours: 2));
  });

  test('reloj atrasado da cero', () {
    expect(awayElapsed(100 * hour, 90 * hour), Duration.zero);
  });

  test('tope de 8 h y ritmo a la mitad', () {
    expect(awayEffectiveSeconds(const Duration(hours: 24)), 14400);
    expect(awayEffectiveSeconds(const Duration(hours: 1)), 1800);
    expect(awayEffectiveSeconds(const Duration(seconds: 59)), 0);
  });
}
