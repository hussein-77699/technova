import 'package:flutter_test/flutter_test.dart';
import 'package:technova_offline/data.dart';
import 'package:technova_offline/engine.dart';

void main() {
  group('rubric', () {
    test('strong report scores high, empty scores low', () {
      final concepts = c([
        'حساب|account', 'كلمة المرور|password', 'صلاحيات|permission',
        'قفل|locked', 'توثيق|document'
      ]);
      final strong = scoreReport(
          'المشكلة فردية في حساب الموظف. فحصت حالة الحساب فوجدته مقفلاً بعد محاولات كلمة مرور خاطئة. '
          'اختبرت الدخول من جهاز آخر وتحقق من الصلاحيات في السجل. الحل إعادة تعيين كلمة المرور وفق السياسة وفك القفل. '
          'النتيجة نجاح الدخول. وثّقت الخطوات في التقرير وأبلغت المدير مع نسخة احتياطية من السجل.',
          concepts);
      expect(strong.total, greaterThanOrEqualTo(65));
      expect(scoreReport('', concepts).total, lessThan(20));
      expect(strong.parts.values.fold<int>(0, (a, b) => a + b),
          strong.total);
    });
  });

  group('subnet', () {
    test('192.168.10.35/26', () {
      final i = subnetCalc('192.168.10.35', 26)!;
      expect(i.network, '192.168.10.0');
      expect(i.broadcast, '192.168.10.63');
      expect(i.mask, '255.255.255.192');
      expect(i.usableHosts, 62);
      expect(i.firstHost, '192.168.10.1');
      expect(i.lastHost, '192.168.10.62');
    });
    test('invalid ip rejected', () {
      expect(subnetCalc('999.1.1.1', 24), isNull);
      expect(subnetCalc('10.0.0.1', 33), isNull);
    });
    test('vlsm allocates largest first', () {
      final a = vlsm('192.168.10.0', 24, [10, 50, 20])!;
      expect(a[0]['hosts'], 50);
      expect(a[0]['prefix'], 26);
      expect(a[1]['prefix'], 27);
      expect(a[2]['prefix'], 28);
      expect(vlsm('192.168.10.0', 30, [100]), isNull);
    });
  });

  group('sql', () {
    test('select where order', () {
      final r = runSql(
          "SELECT name, salary FROM employees WHERE dept = 'IT' ORDER BY salary DESC",
          sqlDb);
      expect(r.error, isNull);
      expect(r.rows.length, 3);
      expect(r.rows.first, ['Omar', '1500']);
    });
    test('count and limit and errors', () {
      expect(runSql('SELECT COUNT(*) FROM tickets', sqlDb).rows.first.first,
          '4');
      expect(
          runSql('SELECT * FROM employees LIMIT 2', sqlDb).rows.length, 2);
      expect(runSql('SELECT x FROM employees', sqlDb).error, isNotNull);
      expect(runSql('DELETE FROM employees', sqlDb).error, isNotNull);
      final open = runSql(
          "SELECT id FROM tickets WHERE status = 'open' AND priority > 2",
          sqlDb);
      expect(open.rows.length, 2);
    });
  });

  group('password & code & career', () {
    test('strong password with mfa scores high', () {
      expect(
          checkPasswordPolicy('Str0ng!Passw0rd#2026', mfa: true).score,
          greaterThanOrEqualTo(85));
      expect(checkPasswordPolicy('password123', reuse: true).score,
          lessThan(40));
    });
    test('code check passes model, fails starter', () {
      final ch = challenges.first;
      expect(
          checkCode(ch.model, ch.required, forbidden: ch.forbidden).score,
          greaterThanOrEqualTo(80));
      expect(
          checkCode('x', ch.required, forbidden: ch.forbidden).score,
          lessThan(50));
    });
    test('career gates require proof', () {
      expect(
          careerLevelIndex(
              attempts: 0,
              avgScore: 0,
              masteredSkills: 0,
              projectsDone: 0,
              ticketsResolved: 0),
          0);
      expect(
          careerLevelIndex(
              attempts: 30,
              avgScore: 90,
              masteredSkills: 13,
              projectsDone: 5,
              ticketsResolved: 10),
          6);
      expect(
          careerLevelIndex(
              attempts: 100,
              avgScore: 40,
              masteredSkills: 0,
              projectsDone: 0,
              ticketsResolved: 0),
          0);
    });
    test('pin hash stable and salted', () {
      expect(hashPin('1234', 'Hussein'), hashPin('1234', 'Hussein'));
      expect(hashPin('1234', 'Hussein') == hashPin('1234', 'Other'), isFalse);
    });
    test('catalog completeness', () {
      expect(companies.length, 14);
      expect(tracks.length, 14);
      expect(personas.length, 10);
      for (final comp in companies) {
        expect(comp.tickets.length, greaterThanOrEqualTo(4),
            reason: comp.id);
      }
    });
  });
}
