import 'dart:convert';
import 'dart:math';

/// Pure-Dart engines: rubric scoring, subnetting, mini SQL, password policy,
/// code auto-check, PIN hashing. All run fully offline on device.

String hashPin(String pin, String salt) {
  // FNV-1a based iterated hash (local PIN obfuscation, not a security vault).
  var h = 0x811c9dc5;
  final s = '$salt::$pin::technova';
  for (var round = 0; round < 2000; round++) {
    for (final c in s.codeUnits) {
      h ^= c + round;
      h = (h * 0x01000193) & 0xffffffff;
      h ^= h >> 13;
    }
  }
  return h.toRadixString(16).padLeft(8, '0');
}

class RubricResult {
  final Map<String, int> parts; // category -> score
  final Map<String, int> maxParts;
  final List<String> hitConcepts;
  final List<String> missedConcepts;
  final List<String> feedback;
  RubricResult(this.parts, this.maxParts, this.hitConcepts,
      this.missedConcepts, this.feedback);
  int get total => parts.values.fold(0, (a, b) => a + b);
}

/// Score a free-text report against expected concepts.
/// Categories (100): understanding 15, evidence 20, tools 20,
/// rootCause 15, solution 15, documentation 15.
RubricResult scoreReport(String text, List<List<String>> concepts,
    {List<String> toolWords = const []}) {
  final t = text.toLowerCase();
  final hit = <String>[];
  final missed = <String>[];
  for (final group in concepts) {
    final found = group.any((w) => t.contains(w.toLowerCase()));
    if (found) {
      hit.add(group.first);
    } else {
      missed.add(group.first);
    }
  }
  final ratio = concepts.isEmpty ? 0.0 : hit.length / concepts.length;
  final words = text.trim().isEmpty
      ? 0
      : text.trim().split(RegExp(r'\s+')).length;
  final depth = min(1.0, words / 90.0);
  const defaultTools = [
    'ping', 'ipconfig', 'ifconfig', 'nslookup', 'tracert', 'traceroute',
    'event viewer', 'سجل', 'log', 'فحص', 'اختبر', 'تحقق', 'قياس', 'مراقبة',
    'monitor', 'test', 'check', 'diagnostic', 'تشخيص', 'أداة', 'tool',
    'console', 'terminal', 'cmd', 'powershell', 'wireshark', 'multimeter',
  ];
  final tools = [...defaultTools, ...toolWords];
  final toolHits = tools.where((w) => t.contains(w.toLowerCase())).length;
  final toolRatio = min(1.0, toolHits / 4.0);
  final hasStructure = ['السبب', 'الحل', 'النتيجة', 'الخطوات', 'cause',
        'solution', 'result', 'steps', 'resolution', 'الخلاصة']
      .where((w) => t.contains(w))
      .length;
  final docRatio = min(1.0, (hasStructure / 3.0) * 0.6 + depth * 0.4);
  final safetyWords = ['نسخة احتياطية', 'backup', 'صلاحية', 'permission',
    'أمان', 'security', 'توثيق', 'document', 'إبلاغ', 'escalat', 'تصعيد'];
  final safety = safetyWords.any((w) => t.contains(w)) ? 1.0 : 0.55;

  int s(double r, int max) => (r.clamp(0, 1) * max).round();
  final parts = <String, int>{
    'understanding': s(ratio * 0.7 + depth * 0.3, 15),
    'evidence': s(ratio * 0.8 + toolRatio * 0.2, 20),
    'tools': s(toolRatio, 20),
    'rootCause': s(ratio, 15),
    'solution': s(ratio * 0.75 + depth * 0.25, 15),
    'documentation': s(docRatio * safety, 15),
  };
  final feedback = <String>[];
  if (words < 30) feedback.add('تقريرك قصير؛ اشرح خطواتك وأدلتك بتفصيل أكبر.');
  if (toolHits < 2) feedback.add('اذكر أدوات الفحص التي استخدمتها فعلاً ونتائجها.');
  if (missed.isNotEmpty) {
    feedback.add('نقاط لم تغطِّها: ${missed.take(4).join('، ')}.');
  }
  if (hasStructure == 0) {
    feedback.add('نظّم التقرير: المشكلة، الفحص، السبب، الحل، النتيجة.');
  }
  if (feedback.isEmpty) feedback.add('تقرير قوي ومنظم؛ واصل بهذا الأسلوب.');
  return RubricResult(
      parts,
      const {
        'understanding': 15, 'evidence': 20, 'tools': 20,
        'rootCause': 15, 'solution': 15, 'documentation': 15,
      },
      hit, missed, feedback);
}

// ---------------- Subnetting ----------------
class SubnetInfo {
  final String network, broadcast, firstHost, lastHost, mask;
  final int prefix, totalHosts, usableHosts;
  SubnetInfo(this.network, this.broadcast, this.firstHost, this.lastHost,
      this.mask, this.prefix, this.totalHosts, this.usableHosts);
}

int? parseIp(String ip) {
  final parts = ip.trim().split('.');
  if (parts.length != 4) return null;
  var v = 0;
  for (final p in parts) {
    final n = int.tryParse(p);
    if (n == null || n < 0 || n > 255 || p.isEmpty) return null;
    v = (v << 8) | n;
  }
  return v;
}

String ipStr(int v) =>
    '${(v >> 24) & 255}.${(v >> 16) & 255}.${(v >> 8) & 255}.${v & 255}';

SubnetInfo? subnetCalc(String ip, int prefix) {
  final addr = parseIp(ip);
  if (addr == null || prefix < 0 || prefix > 32) return null;
  final mask = prefix == 0 ? 0 : (0xffffffff << (32 - prefix)) & 0xffffffff;
  final network = addr & mask;
  final broadcast = network | (~mask & 0xffffffff);
  final total = 1 << (32 - prefix);
  final usable = prefix >= 31 ? total : max(0, total - 2);
  final first = prefix >= 31 ? network : network + 1;
  final last = prefix >= 31 ? broadcast : broadcast - 1;
  return SubnetInfo(ipStr(network), ipStr(broadcast), ipStr(first),
      ipStr(last), ipStr(mask), prefix, total, usable);
}

/// VLSM: allocate subnets for host requirements (largest first).
/// Returns list of {hosts, network, prefix, usable} or null if it doesn't fit.
List<Map<String, dynamic>>? vlsm(String baseIp, int basePrefix,
    List<int> hostReqs) {
  final base = subnetCalc(baseIp, basePrefix);
  if (base == null) return null;
  var cursor = parseIp(base.network)!;
  final end = parseIp(base.broadcast)!;
  final reqs = [...hostReqs]..sort((a, b) => b.compareTo(a));
  final out = <Map<String, dynamic>>[];
  for (final h in reqs) {
    if (h <= 0) return null;
    var bits = 0;
    while ((1 << bits) - 2 < h) {
      bits++;
      if (bits > 32) return null;
    }
    final size = 1 << bits;
    final prefix = 32 - bits;
    // align cursor to block size
    if (cursor % size != 0) cursor += size - (cursor % size);
    if (cursor + size - 1 > end) return null;
    out.add({
      'hosts': h,
      'network': ipStr(cursor),
      'prefix': prefix,
      'usable': size - 2,
      'broadcast': ipStr(cursor + size - 1),
    });
    cursor += size;
  }
  return out;
}

// ---------------- Mini SQL engine ----------------
/// Real (small) SQL engine over in-memory tables:
/// SELECT cols|*|COUNT(*) FROM table [WHERE col op value [AND ...]]
/// [ORDER BY col [DESC]] [LIMIT n]
class SqlResult {
  final List<String> columns;
  final List<List<String>> rows;
  final String? error;
  SqlResult(this.columns, this.rows, [this.error]);
}

SqlResult runSql(String query, Map<String, List<Map<String, Object?>>> db) {
  var q = query.trim();
  if (q.endsWith(';')) q = q.substring(0, q.length - 1).trim();
  final m = RegExp(
          r'^select\s+(.+?)\s+from\s+(\w+)(?:\s+where\s+(.+?))?(?:\s+order\s+by\s+(\w+)(\s+desc|\s+asc)?)?(?:\s+limit\s+(\d+))?$',
          caseSensitive: false, dotAll: true)
      .firstMatch(q);
  if (m == null) {
    return SqlResult([], [],
        'صيغة غير مدعومة. الشكل: SELECT cols FROM table WHERE ... ORDER BY ... LIMIT n');
  }
  final colsPart = m.group(1)!.trim();
  final table = m.group(2)!.toLowerCase();
  final wherePart = m.group(3);
  final orderCol = m.group(4)?.toLowerCase();
  final desc = (m.group(5) ?? '').trim().toLowerCase() == 'desc';
  final limit = m.group(6) == null ? null : int.parse(m.group(6)!);
  final tableRows = db[table];
  if (tableRows == null) {
    return SqlResult([], [], 'جدول غير موجود: $table. الجداول: ${db.keys.join(', ')}');
  }
  if (tableRows.isEmpty) return SqlResult([], []);
  final allCols = tableRows.first.keys.toList();
  var rows = [...tableRows];
  if (wherePart != null) {
    for (final cond in wherePart.split(RegExp(r'\s+and\s+', caseSensitive: false))) {
      final cm = RegExp(r"^(\w+)\s*(>=|<=|<>|!=|=|>|<|like)\s*(.+)$",
              caseSensitive: false)
          .firstMatch(cond.trim());
      if (cm == null) return SqlResult([], [], 'شرط غير مفهوم: $cond');
      final col = cm.group(1)!.toLowerCase();
      final op = cm.group(2)!.toLowerCase();
      var raw = cm.group(3)!.trim();
      if (!allCols.contains(col)) {
        return SqlResult([], [], 'عمود غير موجود: $col. الأعمدة: ${allCols.join(', ')}');
      }
      final isStr = raw.startsWith("'") && raw.endsWith("'");
      if (isStr) raw = raw.substring(1, raw.length - 1);
      final numVal = num.tryParse(raw);
      rows = rows.where((r) {
        final v = r[col];
        if (op == 'like') {
          return v.toString().toLowerCase()
              .contains(raw.replaceAll('%', '').toLowerCase());
        }
        int cmp;
        if (v is num && numVal != null) {
          cmp = v.compareTo(numVal);
        } else {
          cmp = v.toString().compareTo(raw);
        }
        switch (op) {
          case '=': return cmp == 0;
          case '!=': case '<>': return cmp != 0;
          case '>': return cmp > 0;
          case '<': return cmp < 0;
          case '>=': return cmp >= 0;
          case '<=': return cmp <= 0;
        }
        return false;
      }).toList();
    }
  }
  if (orderCol != null) {
    if (!allCols.contains(orderCol)) {
      return SqlResult([], [], 'عمود ترتيب غير موجود: $orderCol');
    }
    rows.sort((a, b) {
      final va = a[orderCol], vb = b[orderCol];
      int c;
      if (va is num && vb is num) {
        c = va.compareTo(vb);
      } else {
        c = va.toString().compareTo(vb.toString());
      }
      return desc ? -c : c;
    });
  }
  if (limit != null && rows.length > limit) rows = rows.sublist(0, limit);
  if (colsPart.toLowerCase() == 'count(*)') {
    return SqlResult(['COUNT(*)'], [['${rows.length}']]);
  }
  final cols = colsPart == '*'
      ? allCols
      : colsPart.split(',').map((c) => c.trim().toLowerCase()).toList();
  for (final c in cols) {
    if (!allCols.contains(c)) {
      return SqlResult([], [], 'عمود غير موجود: $c. الأعمدة: ${allCols.join(', ')}');
    }
  }
  return SqlResult(
      cols, rows.map((r) => cols.map((c) => '${r[c]}').toList()).toList());
}

// ---------------- Password policy (defensive) ----------------
class PolicyResult {
  final int score; // 0-100
  final List<String> issues;
  final List<String> good;
  PolicyResult(this.score, this.issues, this.good);
}

PolicyResult checkPasswordPolicy(String pw,
    {bool mfa = false, bool reuse = false}) {
  var score = 0;
  final issues = <String>[];
  final good = <String>[];
  if (pw.length >= 12) { score += 30; good.add('طول ممتاز (12+)'); }
  else if (pw.length >= 8) { score += 18; issues.add('الطول مقبول، الأفضل 12 حرفاً فأكثر'); }
  else { score += 5; issues.add('قصيرة جداً: أقل من 8 أحرف'); }
  if (RegExp(r'[a-z]').hasMatch(pw) && RegExp(r'[A-Z]').hasMatch(pw)) {
    score += 15; good.add('أحرف كبيرة وصغيرة');
  } else { issues.add('استخدم أحرفاً كبيرة وصغيرة'); }
  if (RegExp(r'\d').hasMatch(pw)) { score += 15; good.add('تحتوي أرقاماً'); }
  else { issues.add('أضف أرقاماً'); }
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(pw)) { score += 15; good.add('تحتوي رموزاً'); }
  else { issues.add('أضف رموزاً خاصة'); }
  const common = ['password', '123456', 'qwerty', 'admin', 'letmein', '111111'];
  if (common.any((c) => pw.toLowerCase().contains(c))) {
    score -= 25; issues.add('تحتوي نمطاً شائعاً سهل التخمين');
  }
  if (mfa) { score += 20; good.add('التحقق بخطوتين مفعّل'); }
  else { issues.add('فعّل التحقق بخطوتين (MFA)'); }
  if (reuse) { score -= 20; issues.add('إعادة استخدام نفس كلمة المرور خطر كبير'); }
  else { score += 5; good.add('غير معاد استخدامها'); }
  return PolicyResult(score.clamp(0, 100), issues, good);
}

// ---------------- Code auto-check (honest: NOT execution) ----------------
class CodeCheck {
  final int score;
  final List<String> passed;
  final List<String> failed;
  CodeCheck(this.score, this.passed, this.failed);
}

/// Static auto-check of submitted code against required/forbidden patterns.
/// This does NOT execute the code; the UI labels it as such.
CodeCheck checkCode(String code, List<String> required,
    {List<String> forbidden = const [], int minLines = 3}) {
  final passed = <String>[];
  final failed = <String>[];
  final lines = code.trim().split('\n').where((l) => l.trim().isNotEmpty).length;
  for (final r in required) {
    if (code.contains(r)) {
      passed.add('يحتوي: $r');
    } else {
      failed.add('ينقصه: $r');
    }
  }
  for (final f in forbidden) {
    if (code.contains(f)) {
      failed.add('يحتوي عنصراً ممنوعاً: $f');
    } else {
      passed.add('خالٍ من: $f');
    }
  }
  if (lines >= minLines) {
    passed.add('حجم كود كافٍ ($lines أسطر)');
  } else {
    failed.add('الكود قصير جداً ($lines أسطر)');
  }
  final hasComment = code.contains('//') || code.contains('#');
  if (hasComment) {
    passed.add('موثّق بتعليقات');
  } else {
    failed.add('أضف تعليقاً يشرح الحل');
  }
  final total = passed.length + failed.length;
  final score = total == 0 ? 0 : (passed.length / total * 100).round();
  return CodeCheck(score, passed, failed);
}

String prettyJson(Object? o) =>
    const JsonEncoder.withIndent('  ').convert(o);

const careerLevels = [
  'IT Intern', 'Junior IT Specialist', 'IT Specialist',
  'Mid-Level Engineer', 'Senior Engineer', 'Team Leader', 'IT Manager',
];

/// Promotion gate: returns level index from proven work.
int careerLevelIndex(
    {required int attempts,
    required double avgScore,
    required int masteredSkills,
    required int projectsDone,
    required int ticketsResolved}) {
  var lvl = 0;
  if (attempts >= 3 && avgScore >= 50) lvl = 1;
  if (attempts >= 8 && avgScore >= 60 && ticketsResolved >= 3) lvl = 2;
  if (masteredSkills >= 3 && projectsDone >= 1 && avgScore >= 65) lvl = 3;
  if (masteredSkills >= 6 && projectsDone >= 2 && avgScore >= 72) lvl = 4;
  if (masteredSkills >= 9 && projectsDone >= 3 && avgScore >= 78) lvl = 5;
  if (masteredSkills >= 12 && projectsDone >= 4 && avgScore >= 85) lvl = 6;
  return lvl;
}
