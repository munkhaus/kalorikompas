import 'package:kit_core_domain/kit_core_domain.dart';
import 'package:test/test.dart';

void main() {
  group('LocalizedAmountParser', () {
    test('parses Danish/EU and US/JP thousands and decimals accurately', () {
      expect(LocalizedAmountParser.parseNonNegative('1.200', dotIsThousands: true), 1200.0);
      expect(LocalizedAmountParser.parseNonNegative('1.250,50 kr.', dotIsThousands: true), 1250.5);
      expect(LocalizedAmountParser.parseNonNegative('125,50', dotIsThousands: true), 125.5);
      expect(LocalizedAmountParser.parseNonNegative('€49,95', dotIsThousands: true), 49.95);
      expect(LocalizedAmountParser.parseNonNegative('1,200', dotIsThousands: false), 1200.0);
      expect(LocalizedAmountParser.parseNonNegative('\$1,250.50', dotIsThousands: false), 1250.5);
      expect(LocalizedAmountParser.parseNonNegative('-50', dotIsThousands: true), isNull);
      expect(LocalizedAmountParser.parsePositive('0', dotIsThousands: true), isNull);
      expect(LocalizedAmountParser.parseNonNegative('0', dotIsThousands: true), 0.0);
    });
  });

  group('MinorUnitMoney & CivilDate', () {
    test('preserves exact integer arithmetic and DST-safe calendar deltas', () {
      const a = MinorUnitMoney(1995, 'DKK');
      const b = MinorUnitMoney(505, 'DKK');
      expect((a + b).minorUnits, 2500);
      expect(const CivilDate(2026, 3, 28).daysUntil(const CivilDate(2026, 3, 30)), 2);
    });
  });
}
