import 'dart:convert';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'data.dart';
import 'engine.dart';

void main() => runApp(const TechnovaApp());

List<List<String>> c2(List<String> xs) =>
    xs.map((x) => x.split('|')).toList();

class Store extends ChangeNotifier {
  Map<String, dynamic> s = {
    'profiles': <dynamic>[],
    'current': null,
    'customCompanies': <dynamic>[],
    'customTracks': <dynamic>[],
    'customTasks': <dynamic>[],
    'settings': {'lang': 'ar', 'dark': true},
  };
  bool loaded = false;
  SharedPreferences? _prefs;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString('technova_state_v1');
    if (raw != null) {
      try {
        s = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {}
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> save() async {
    await _prefs?.setString('technova_state_v1', jsonEncode(s));
    notifyListeners();
  }

  String get lang => (s['settings'] as Map)['lang'] as String? ?? 'ar';
  bool get dark => (s['settings'] as Map)['dark'] as bool? ?? true;
  bool get isAr => lang == 'ar';
  String tr(String ar, String en) => isAr ? ar : en;

  List<dynamic> get profiles => s['profiles'] as List<dynamic>;
  Map<String, dynamic>? get profile {
    final id = s['current'];
    for (final p in profiles) {
      if ((p as Map)['id'] == id) return p as Map<String, dynamic>;
    }
    return null;
  }

  List<Company> get allCompanies {
    final out = [...companies];
    for (final c in (s['customCompanies'] as List)) {
      final m = c as Map;
      final depts =
          ((m['depts'] as List?) ?? ['تقنية المعلومات']).cast<String>();
      out.add(Company(
        m['id'] as String, m['ar'] as String, m['ar'] as String,
        'مخصصة', m['about'] as String? ?? '',
        depts,
        ((m['systems'] as List?) ?? []).cast<String>(),
        [
          TicketTemplate(
              m['ticketTitle'] as String? ?? 'بلاغ عام',
              depts.first,
              m['ticketDesc'] as String? ??
                  'بلاغ من موظف يحتاج تشخيصاً وتوثيقاً.',
              'متوسطة', 'Other',
              'تحديد النطاق والأثر، جمع الأدلة، فحص منهجي، حل موثق، ومتابعة مع الموظف.',
              c2(['نطاق|أثر', 'أدلة', 'فحص', 'حل', 'توثيق']))
        ],
      ));
    }
    return out;
  }

  List<Track> get allTracks {
    final out = [...tracks];
    for (final t in (s['customTracks'] as List)) {
      final m = t as Map;
      out.add(Track(
        m['id'] as String, m['ar'] as String, m['ar'] as String, '⭐',
        ((m['skills'] as List?) ?? []).cast<String>(),
        m['concept'] as String? ?? '',
        m['example'] as String? ?? '',
        m['applied'] as String? ?? '',
        m['harder'] as String? ?? '',
        m['model'] as String? ?? '',
        c2(['فحص', 'أدلة', 'حل', 'توثيق']),
      ));
    }
    return out;
  }

  Company? companyOf(Map p) {
    for (final c in allCompanies) {
      if (c.id == p['companyId']) return c;
    }
    return null;
  }

  bool planAtLeast(Map p, String needed) {
    const order = ['free', 'student', 'professional', 'institution'];
    return order.indexOf(p['plan'] as String? ?? 'free') >=
        order.indexOf(needed);
  }
}

final store = Store();

Map<String, dynamic> newProfile(String name, String pin, bool first) => {
      'id': 'u${DateTime.now().millisecondsSinceEpoch}',
      'name': name,
      'pinHash': pin.isEmpty ? '' : hashPin(pin, name),
      'role': first ? 'admin' : 'student',
      'plan': first ? 'institution' : 'free',
      'companyId': null,
      'tracks': <dynamic>[],
      'levelScore': 0,
      'tickets': <dynamic>[],
      'attempts': <dynamic>[],
      'mastery': <String, dynamic>{},
      'projects': <String, dynamic>{},
      'snippets': <dynamic>[],
      'messages': <dynamic>[],
      'lessonsDone': <String, dynamic>{},
      'labsDone': <String, dynamic>{},
      'challengesDone': <String, dynamic>{},
      'members': <dynamic>[],
    };

void recordAttempt(Map p, String kind, String title, int score) {
  (p['attempts'] as List).add({
    'kind': kind,
    'title': title,
    'score': score,
    'date': DateTime.now().toIso8601String().substring(0, 10),
  });
}

double avgScore(Map p) {
  final a = p['attempts'] as List;
  if (a.isEmpty) return 0;
  return a.fold<num>(0, (s, e) => s + ((e as Map)['score'] as num)) / a.length;
}

int masteredCount(Map p) =>
    (p['mastery'] as Map).values.where((v) => (v as num) >= 70).length;

int projectsDone(Map p) => (p['projects'] as Map)
    .values
    .where((v) => ((v as Map)['score'] as num? ?? 0) >= 60)
    .length;

int ticketsResolved(Map p) => (p['tickets'] as List)
    .where((t) => ['resolved', 'closed'].contains((t as Map)['status']))
    .length;

int levelOf(Map p) => careerLevelIndex(
      attempts: (p['attempts'] as List).length,
      avgScore: avgScore(p),
      masteredSkills: masteredCount(p),
      projectsDone: projectsDone(p),
      ticketsResolved: ticketsResolved(p),
    );

class TechnovaApp extends StatefulWidget {
  const TechnovaApp({super.key});
  @override
  State<TechnovaApp> createState() => _TechnovaAppState();
}

class _TechnovaAppState extends State<TechnovaApp> {
  @override
  void initState() {
    super.initState();
    store.load();
    store.addListener(() => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    final seed = const Color(0xFF0EA5A4);
    return MaterialApp(
      title: 'TECHNOVA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
              seedColor: seed, brightness: Brightness.light),
          useMaterial3: true),
      darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
              seedColor: seed, brightness: Brightness.dark),
          useMaterial3: true),
      themeMode: store.dark ? ThemeMode.dark : ThemeMode.light,
      home: Directionality(
        textDirection: store.isAr ? TextDirection.rtl : TextDirection.ltr,
        child: !store.loaded
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : store.profile == null
                ? const ProfilesScreen()
                : (store.profile!['companyId'] == null
                    ? const OnboardingScreen()
                    : const Shell()),
      ),
    );
  }
}

Widget card(BuildContext ctx, Widget child) => Card(
    margin: const EdgeInsets.symmetric(vertical: 6),
    child: Padding(padding: const EdgeInsets.all(14), child: child));

void snack(BuildContext ctx, String msg) =>
    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(msg)));

void push(BuildContext ctx, Widget w) => Navigator.push(
    ctx,
    MaterialPageRoute(
        builder: (_) => Directionality(
            textDirection:
                store.isAr ? TextDirection.rtl : TextDirection.ltr,
            child: w)));

class ProfilesScreen extends StatefulWidget {
  const ProfilesScreen({super.key});
  @override
  State<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends State<ProfilesScreen> {
  final nameC = TextEditingController();
  final pinC = TextEditingController();

  Future<void> create() async {
    final name = nameC.text.trim();
    if (name.isEmpty) {
      snack(context, store.tr('أدخل اسمك', 'Enter your name'));
      return;
    }
    final first = store.profiles.isEmpty;
    final p = newProfile(name, pinC.text.trim(), first);
    store.profiles.add(p);
    store.s['current'] = p['id'];
    await store.save();
  }

  Future<void> login(Map p) async {
    if ((p['pinHash'] as String).isNotEmpty) {
      final pin = await showDialog<String>(
        context: context,
        builder: (ctx) {
          final c = TextEditingController();
          return AlertDialog(
            title: Text(store.tr('أدخل رمز PIN', 'Enter PIN')),
            content: TextField(
                controller: c,
                obscureText: true,
                keyboardType: TextInputType.number),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, c.text),
                  child: Text(store.tr('دخول', 'Login'))),
            ],
          );
        },
      );
      if (pin == null || hashPin(pin, p['name'] as String) != p['pinHash']) {
        if (mounted) snack(context, store.tr('رمز خاطئ', 'Wrong PIN'));
        return;
      }
    }
    store.s['current'] = p['id'];
    await store.save();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          const SizedBox(height: 30),
          const Icon(Icons.rocket_launch, size: 64, color: Color(0xFF0EA5A4)),
          const Center(
              child: Text('TECHNOVA',
                  style:
                      TextStyle(fontSize: 34, fontWeight: FontWeight.bold))),
          Center(
              child: Text(store.tr('محاكاة مهنية IT — تعمل دون إنترنت',
                  'IT Career Simulator — fully offline'))),
          const Center(
              child: Text('Learn by Doing. Work by Simulation.',
                  textDirection: TextDirection.ltr)),
          const SizedBox(height: 24),
          if (store.profiles.isNotEmpty) ...[
            Text(store.tr('ملفات على هذا الجهاز', 'Profiles on this device'),
                style: Theme.of(context).textTheme.titleMedium),
            for (final p in store.profiles)
              card(
                  context,
                  ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text((p as Map)['name'] as String),
                    subtitle: Text(
                        '${p['role']} • ${p['plan']} • ${store.tr('محاولات', 'attempts')}: ${(p['attempts'] as List).length}'),
                    trailing: const Icon(Icons.login),
                    onTap: () => login(p as Map<String, dynamic>),
                  )),
            const Divider(height: 32),
          ],
          Text(store.tr('إنشاء ملف جديد', 'Create new profile'),
              style: Theme.of(context).textTheme.titleMedium),
          TextField(
              controller: nameC,
              decoration:
                  InputDecoration(labelText: store.tr('الاسم', 'Name'))),
          TextField(
              controller: pinC,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: store.tr('رمز PIN (اختياري)', 'PIN (optional)'))),
          const SizedBox(height: 12),
          FilledButton(
              onPressed: create,
              child: Text(store.tr('إنشاء والدخول', 'Create & enter'))),
          const SizedBox(height: 8),
          Text(store.tr(
              'أول ملف على الجهاز يصبح المشرف بخطة مؤسسة. بياناتك محفوظة على هاتفك فقط.',
              'First profile becomes admin (Institution). Data stays on your phone.')),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            TextButton(
                onPressed: () async {
                  (store.s['settings'] as Map)['lang'] =
                      store.isAr ? 'en' : 'ar';
                  await store.save();
                },
                child: Text(store.isAr ? 'English' : 'العربية')),
            TextButton(
                onPressed: () async {
                  (store.s['settings'] as Map)['dark'] = !store.dark;
                  await store.save();
                },
                child: Text(store.tr('داكن/فاتح', 'Dark/Light'))),
          ]),
        ]),
      ),
    );
  }
}

// ---------------- Onboarding ----------------
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int step = 0;
  final answers = <int, int>{};
  String? companyId;
  final chosenTracks = <String>{};

  void generateTickets(Map p, Company comp) {
    final list = p['tickets'] as List;
    var n = list.length;
    for (final t in comp.tickets) {
      n++;
      list.add({
        'id': 'TN-${1000 + n}',
        'templateTitle': t.title,
        'dept': t.dept,
        'desc': t.desc,
        'priority': t.priority,
        'type': t.type,
        'status': 'open',
        'companyId': comp.id,
        'history': <dynamic>[],
        'score': null,
        'date': DateTime.now().toIso8601String().substring(0, 10),
      });
    }
  }

  Future<void> finish() async {
    final p = store.profile!;
    final correct = assessmentQuiz.asMap().entries.where((e) {
      return answers[e.key] == e.value['answer'];
    }).length;
    p['levelScore'] = (correct / assessmentQuiz.length * 100).round();
    p['companyId'] = companyId;
    p['tracks'] = chosenTracks.toList();
    final comp = store.companyOf(p)!;
    generateTickets(p, comp);
    (p['messages'] as List).add({
      'from': 'سارة الحربي — IT Manager',
      'text':
          'أهلاً ${p['name']} في ${comp.ar}. عُيّنت في قسم تقنية المعلومات، ووصلتك ${comp.tickets.length} تذاكر. ابدأ بالأعلى أولوية ووثّق كل خطوة.',
      'mine': false,
    });
    await store.save();
    if (mounted) {
      push(context, JobAssignmentScreen(comp: comp));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    return Scaffold(
      appBar: AppBar(
          title: Text(store.tr('إعداد ملفك الوظيفي', 'Set up your profile'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        LinearProgressIndicator(value: (step + 1) / 3),
        const SizedBox(height: 16),
        if (step == 0) ...[
          Text(store.tr('تقييم مستوى سريع', 'Quick level assessment'),
              style: Theme.of(context).textTheme.titleLarge),
          for (var i = 0; i < assessmentQuiz.length; i++)
            card(
                context,
                Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(assessmentQuiz[i]['q'] as String,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      for (var j = 0;
                          j <
                              (assessmentQuiz[i]['options'] as List).length;
                          j++)
                        RadioListTile<int>(
                          value: j,
                          groupValue: answers[i],
                          onChanged: (v) => setState(() => answers[i] = v!),
                          title: Text((assessmentQuiz[i]['options'] as List)[j]
                              as String),
                          dense: true,
                        ),
                    ])),
          FilledButton(
              onPressed: answers.length == assessmentQuiz.length
                  ? () => setState(() => step = 1)
                  : null,
              child: Text(store.tr('التالي: اختيار الشركة', 'Next: company'))),
        ],
        if (step == 1) ...[
          Text(store.tr('اختر شركتك الافتراضية', 'Choose your company'),
              style: Theme.of(context).textTheme.titleLarge),
          for (final comp in store.allCompanies)
            card(
                context,
                ListTile(
                  leading: Icon(companyId == comp.id
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked),
                  title: Text(store.isAr ? comp.ar : comp.en),
                  subtitle: Text(
                      '${comp.sector} • ${comp.depts.join('، ')}\n${comp.about}'),
                  isThreeLine: true,
                  onTap: () => setState(() => companyId = comp.id),
                )),
          FilledButton(
              onPressed:
                  companyId == null ? null : () => setState(() => step = 2),
              child: Text(store.tr('التالي: التخصصات', 'Next: specialties'))),
        ],
        if (step == 2) ...[
          Text(
              store.tr('اختر تخصصاتك (حتى 4)', 'Choose specialties (up to 4)'),
              style: Theme.of(context).textTheme.titleLarge),
          for (final t in store.allTracks)
            card(
                context,
                CheckboxListTile(
                  value: chosenTracks.contains(t.id),
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      if (chosenTracks.length < 4) chosenTracks.add(t.id);
                    } else {
                      chosenTracks.remove(t.id);
                    }
                  }),
                  title: Text('${t.icon} ${store.isAr ? t.ar : t.en}'),
                  subtitle: Text(t.skills.join(' • ')),
                )),
          FilledButton(
              onPressed: chosenTracks.isEmpty ? null : finish,
              child: Text(store.tr(
                  'استلام التعيين الوظيفي', 'Receive job assignment'))),
        ],
        const SizedBox(height: 8),
        Text('${store.tr('الموظف', 'Employee')}: ${p['name']}'),
      ]),
    );
  }
}

class JobAssignmentScreen extends StatelessWidget {
  final Company comp;
  const JobAssignmentScreen({super.key, required this.comp});
  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    final trackNames = (p['tracks'] as List)
        .map((id) => store.allTracks
            .firstWhere((t) => t.id == id,
                orElse: () => store.allTracks.first)
            .ar)
        .join('، ');
    final rows = <List<String>>[
      [store.tr('الشركة', 'Company'), comp.ar],
      [store.tr('القسم', 'Department'), 'تقنية المعلومات IT'],
      [store.tr('المسمى الوظيفي', 'Job title'), 'Junior IT Specialist'],
      [store.tr('المدير المباشر', 'Manager'), 'سارة الحربي — IT Manager'],
      [store.tr('التخصصات', 'Specialties'), trackNames],
      [store.tr('مستوى التقييم', 'Assessment'), '${p['levelScore']}/100'],
      [store.tr('الأقسام التي تخدمها', 'Departments'), comp.depts.join('، ')],
      [store.tr('الأنظمة', 'Systems'), comp.systems.join('، ')],
      [store.tr('ساعات العمل الافتراضية', 'Hours'), 'الأحد–الخميس 8–16'],
      [store.tr('مدة التدريب', 'Duration'), '12 أسبوعاً محاكاة'],
      [
        store.tr('مسؤولياتك', 'Responsibilities'),
        'استقبال البلاغات، تشخيص الأعطال، تنفيذ مهام ومختبرات ومشاريع، كتابة تقارير موثقة، والترقي بإثبات الكفاءة.'
      ],
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Job Assignment')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Icon(Icons.badge, size: 56, color: Color(0xFF0EA5A4)),
        Center(
            child: Text(store.tr('تعيينك الوظيفي', 'Your job assignment'),
                style: Theme.of(context).textTheme.headlineSmall)),
        for (final r in rows)
          card(
              context,
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                    width: 130,
                    child: Text(r[0],
                        style: const TextStyle(fontWeight: FontWeight.bold))),
                Expanded(child: Text(r[1])),
              ])),
        FilledButton(
            onPressed: () =>
                Navigator.popUntil(context, (route) => route.isFirst),
            child: Text(store.tr('بدء العمل', 'Start working'))),
      ]),
    );
  }
}

// ---------------- Shell / Dashboard ----------------
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int idx = 0;
  @override
  Widget build(BuildContext context) {
    final pages = [
      const Dashboard(),
      const TicketsScreen(),
      const LearnScreen(),
      const AiChatScreen(),
      const MoreScreen(),
    ];
    return Scaffold(
      body: pages[idx],
      bottomNavigationBar: NavigationBar(
        selectedIndex: idx,
        onDestinationSelected: (i) => setState(() => idx = i),
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.dashboard),
              label: store.tr('لوحتي', 'Home')),
          NavigationDestination(
              icon: const Icon(Icons.confirmation_number),
              label: store.tr('التذاكر', 'Tickets')),
          NavigationDestination(
              icon: const Icon(Icons.school),
              label: store.tr('التدريب', 'Learn')),
          NavigationDestination(
              icon: const Icon(Icons.smart_toy),
              label: store.tr('المدير AI', 'AI Manager')),
          NavigationDestination(
              icon: const Icon(Icons.more_horiz),
              label: store.tr('المزيد', 'More')),
        ],
      ),
    );
  }
}

class Dashboard extends StatelessWidget {
  const Dashboard({super.key});
  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    final comp = store.companyOf(p);
    final open = (p['tickets'] as List)
        .where((t) => (t as Map)['status'] == 'open')
        .length;
    final lvl = levelOf(p);
    final day = DateTime.now().day;
    final daily = <String>[
      store.tr('عالج تذكرة واحدة ووثّق تقريرها', 'Resolve one ticket'),
      store.tr('أكمل درساً في تخصصك', 'Complete a lesson'),
      store.tr('نفّذ مختبراً عملياً', 'Do a practical lab'),
      store.tr('حل تحدي كود', 'Solve a code challenge'),
      store.tr('تقدّم في مشروعك', 'Advance your project'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('TECHNOVA'), actions: [
        IconButton(
            icon: const Icon(Icons.logout),
            tooltip: store.tr('تبديل ملف', 'Switch profile'),
            onPressed: () async {
              store.s['current'] = null;
              await store.save();
            }),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${store.tr('أهلاً', 'Hello')} ${p['name']} 👋',
            style: Theme.of(context).textTheme.headlineSmall),
        Text(
            '${comp?.ar ?? ''} • ${careerLevels[lvl]} • ${store.tr('خطة', 'Plan')}: ${p['plan']}'),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: (lvl + 1) / careerLevels.length),
        Text(store.tr(
            'المستوى المهني ${lvl + 1} من ${careerLevels.length} — الترقية بالكفاءة المثبتة لا بالنقاط فقط',
            'Career level ${lvl + 1}/${careerLevels.length}')),
        Row(children: [
          Expanded(
              child: card(
                  context,
                  Column(children: [
                    Text('$open',
                        style: Theme.of(context).textTheme.headlineMedium),
                    Text(store.tr('تذاكر مفتوحة', 'Open tickets')),
                  ]))),
          Expanded(
              child: card(
                  context,
                  Column(children: [
                    Text(avgScore(p).toStringAsFixed(0),
                        style: Theme.of(context).textTheme.headlineMedium),
                    Text(store.tr('متوسط تقييمك /100', 'Avg score /100')),
                  ]))),
          Expanded(
              child: card(
                  context,
                  Column(children: [
                    Text('${masteredCount(p)}',
                        style: Theme.of(context).textTheme.headlineMedium),
                    Text(store.tr('مهارات متقنة', 'Mastered')),
                  ]))),
        ]),
        Text(store.tr('مهام اليوم', "Today's tasks"),
            style: Theme.of(context).textTheme.titleLarge),
        for (var i = 0; i < 3; i++)
          card(
              context,
              ListTile(
                leading: const Icon(Icons.task_alt),
                title: Text(daily[(day + i) % daily.length]),
                subtitle: Text(i == 0
                    ? store.tr('يومية', 'Daily')
                    : store.tr('أسبوعية', 'Weekly')),
              )),
        for (final t in (store.s['customTasks'] as List))
          card(
              context,
              ListTile(
                leading: const Icon(Icons.assignment),
                title: Text((t as Map)['title'] as String),
                subtitle: Text(t['desc'] as String? ?? ''),
              )),
        Text(store.tr('آخر رسائل المدير', 'Latest manager messages'),
            style: Theme.of(context).textTheme.titleLarge),
        for (final m in (p['messages'] as List).reversed.take(3))
          card(
              context,
              ListTile(
                leading: const Icon(Icons.mail),
                title: Text((m as Map)['from'] as String),
                subtitle: Text(m['text'] as String),
              )),
        OutlinedButton.icon(
          icon: const Icon(Icons.badge),
          label: Text(store.tr('عرض تعييني الوظيفي', 'View job assignment')),
          onPressed: comp == null
              ? null
              : () => push(context, JobAssignmentScreen(comp: comp)),
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.swap_horiz),
          label: Text(store.tr(
              'تغيير الشركة/التخصص (تذاكر جديدة)', 'Change company/specialty')),
          onPressed: () async {
            p['companyId'] = null;
            await store.save();
          },
        ),
      ]),
    );
  }
}

// ---------------- Rubric display ----------------
const rubricLabels = {
  'understanding': 'فهم المشكلة',
  'evidence': 'تحليل الأدلة',
  'tools': 'أدوات الفحص',
  'rootCause': 'تحديد السبب',
  'solution': 'الحل',
  'documentation': 'التوثيق والتقرير',
};

Widget rubricWidget(BuildContext ctx, RubricResult r, String model) {
  return card(
      ctx,
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${store.tr('تقييمك', 'Your score')}: ${r.total}/100',
            style: Theme.of(ctx).textTheme.titleLarge),
        for (final e in r.parts.entries)
          Row(children: [
            SizedBox(width: 120, child: Text(rubricLabels[e.key] ?? e.key)),
            Expanded(
                child: LinearProgressIndicator(
                    value: e.value / (r.maxParts[e.key] ?? 1))),
            SizedBox(width: 56, child: Text(' ${e.value}/${r.maxParts[e.key]}')),
          ]),
        const SizedBox(height: 8),
        for (final f in r.feedback) Text('• $f'),
        const Divider(),
        Text(store.tr('الإجابة النموذجية', 'Model answer'),
            style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(model),
      ]));
}

// ---------------- Tickets ----------------
class TicketsScreen extends StatefulWidget {
  const TicketsScreen({super.key});
  @override
  State<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends State<TicketsScreen> {
  String filter = 'all';
  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    final tickets = (p['tickets'] as List).where((t) {
      return filter == 'all' || (t as Map)['status'] == filter;
    }).toList();
    return Scaffold(
      appBar: AppBar(
          title: Text(store.tr('نظام التذاكر', 'Ticket System')),
          actions: [
            IconButton(
              icon: const Icon(Icons.add_alert),
              tooltip: store.tr('بلاغ جديد من موظف', 'New employee report'),
              onPressed: () async {
                final comp = store.companyOf(p);
                if (comp == null) return;
                final t = comp.tickets[
                    Random().nextInt(comp.tickets.length)];
                (p['tickets'] as List).add({
                  'id': 'TN-${1000 + (p['tickets'] as List).length + 1}',
                  'templateTitle': t.title,
                  'dept': t.dept,
                  'desc': t.desc,
                  'priority': t.priority,
                  'type': t.type,
                  'status': 'open',
                  'companyId': comp.id,
                  'history': <dynamic>[],
                  'score': null,
                  'date':
                      DateTime.now().toIso8601String().substring(0, 10),
                });
                await store.save();
                setState(() {});
              },
            ),
          ]),
      body: Column(children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final f in [
              ['all', 'الكل'],
              ['open', 'مفتوحة'],
              ['in_progress', 'قيد المعالجة'],
              ['pending', 'معلقة'],
              ['escalated', 'مصعّدة'],
              ['resolved', 'محلولة'],
              ['closed', 'مغلقة'],
            ])
              Padding(
                padding: const EdgeInsets.all(4),
                child: ChoiceChip(
                  label: Text(f[1]),
                  selected: filter == f[0],
                  onSelected: (_) => setState(() => filter = f[0]),
                ),
              ),
          ]),
        ),
        Expanded(
          child: tickets.isEmpty
              ? Center(
                  child: Text(store.tr(
                      'لا تذاكر هنا. اضغط + لبلاغ جديد.', 'No tickets here.')))
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    for (final t in tickets)
                      card(
                          context,
                          ListTile(
                            leading: Icon(
                              (t as Map)['priority'] == 'حرجة'
                                  ? Icons.warning
                                  : Icons.confirmation_number,
                              color: t['priority'] == 'حرجة'
                                  ? Colors.red
                                  : null,
                            ),
                            title: Text(
                                '${t['id']} — ${t['templateTitle']}'),
                            subtitle: Text(
                                '${t['dept']} • ${t['type']} • ${store.tr('أولوية', 'Priority')}: ${t['priority']} • ${t['status']}${t['score'] != null ? ' • ${t['score']}/100' : ''}'),
                            trailing: const Icon(Icons.arrow_forward_ios),
                            onTap: () async {
                              await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => Directionality(
                                          textDirection: store.isAr
                                              ? TextDirection.rtl
                                              : TextDirection.ltr,
                                          child: TicketDetail(
                                              ticket: t as Map<String, dynamic>))));
                              setState(() {});
                            },
                          )),
                  ],
                ),
        ),
      ]),
    );
  }
}

class TicketDetail extends StatefulWidget {
  final Map<String, dynamic> ticket;
  const TicketDetail({super.key, required this.ticket});
  @override
  State<TicketDetail> createState() => _TicketDetailState();
}

class _TicketDetailState extends State<TicketDetail> {
  final reportC = TextEditingController();
  RubricResult? result;
  String? model;

  TicketTemplate? template() {
    final comp = store.allCompanies.firstWhere(
        (c) => c.id == widget.ticket['companyId'],
        orElse: () => companies.first);
    for (final t in comp.tickets) {
      if (t.title == widget.ticket['templateTitle']) return t;
    }
    return comp.tickets.first;
  }

  Future<void> submit() async {
    final p = store.profile!;
    final t = template()!;
    final r = scoreReport(reportC.text, t.concepts);
    widget.ticket['status'] = r.total >= 50 ? 'resolved' : 'in_progress';
    widget.ticket['score'] = r.total;
    (widget.ticket['history'] as List).add({
      'date': DateTime.now().toIso8601String().substring(0, 16),
      'report': reportC.text,
      'score': r.total,
    });
    recordAttempt(p, 'ticket', t.title, r.total);
    final mastery = p['mastery'] as Map;
    final key = 'ticket:${t.type}';
    mastery[key] = max((mastery[key] as num? ?? 0).toInt(), r.total);
    (p['messages'] as List).add({
      'from': 'سارة الحربي — IT Manager',
      'text': r.total >= 70
          ? 'أحسنت في تذكرة ${widget.ticket['id']} (${r.total}/100). توثيقك يتحسن.'
          : 'راجعت تذكرة ${widget.ticket['id']} (${r.total}/100). ركّز على: ${r.missedConcepts.take(2).join('، ')} وحاول مجدداً.',
      'mine': false,
    });
    await store.save();
    setState(() {
      result = r;
      model = t.model;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.ticket;
    return Scaffold(
      appBar: AppBar(title: Text('${t['id']}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(t['templateTitle'] as String,
            style: Theme.of(context).textTheme.titleLarge),
        Text(
            '${store.tr('القسم', 'Dept')}: ${t['dept']} • ${t['type']} • ${store.tr('أولوية', 'Priority')}: ${t['priority']} • ${store.tr('الحالة', 'Status')}: ${t['status']} • ${t['date']}'),
        const SizedBox(height: 8),
        card(context, Text(t['desc'] as String)),
        Wrap(spacing: 6, children: [
          for (final st in ['in_progress', 'pending', 'escalated', 'closed'])
            OutlinedButton(
              onPressed: () async {
                t['status'] = st;
                await store.save();
                setState(() {});
              },
              child: Text(st),
            ),
        ]),
        const SizedBox(height: 12),
        Text(
            store.tr(
                'اكتب تقرير التشخيص والحل (لن ترى الحل النموذجي قبل محاولتك)',
                'Write diagnosis & resolution (model answer after attempt)'),
            style: const TextStyle(fontWeight: FontWeight.bold)),
        TextField(
          controller: reportC,
          maxLines: 8,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            hintText: store.tr(
                'المشكلة ونطاقها... أدوات الفحص ونتائجها... السبب... الحل... النتيجة والتوثيق...',
                'Problem, tools, cause, solution, result...'),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
            onPressed: submit,
            child: Text(store.tr('تقديم للتصحيح', 'Submit for grading'))),
        if (result != null) rubricWidget(context, result!, model ?? ''),
        if ((t['history'] as List).isNotEmpty) ...[
          const Divider(),
          Text(store.tr('سجل المعالجة', 'History'),
              style: Theme.of(context).textTheme.titleMedium),
          for (final h in (t['history'] as List).reversed)
            card(
                context,
                Text(
                    '${(h as Map)['date']} • ${h['score']}/100\n${h['report']}')),
        ],
      ]),
    );
  }
}

// ---------------- Learn: lessons, labs, code ----------------
class LearnScreen extends StatelessWidget {
  const LearnScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    final myTracks = (p['tracks'] as List).cast<String>();
    return Scaffold(
      appBar: AppBar(title: Text(store.tr('التدريب العملي', 'Training'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(store.tr('دروس تخصصاتك', 'Your specialty lessons'),
            style: Theme.of(context).textTheme.titleLarge),
        for (final t in store.allTracks.where((t) => myTracks.contains(t.id)))
          card(
              context,
              ListTile(
                leading: Text(t.icon, style: const TextStyle(fontSize: 26)),
                title: Text(store.isAr ? t.ar : t.en),
                subtitle: Text(
                    '${t.skills.join(' • ')}${(p['lessonsDone'] as Map).containsKey(t.id) ? '\n✓ ${(p['lessonsDone'] as Map)[t.id]}/100' : ''}'),
                trailing: const Icon(Icons.arrow_forward_ios),
                onTap: () => push(context, LessonScreen(track: t)),
              )),
        ExpansionTile(
          title: Text(store.tr('كل التخصصات', 'All specialties')),
          children: [
            for (final t in store.allTracks)
              ListTile(
                leading: Text(t.icon),
                title: Text(store.isAr ? t.ar : t.en),
                onTap: () => push(context, LessonScreen(track: t)),
              ),
          ],
        ),
        const Divider(),
        Text(store.tr('المختبرات العملية', 'Practical labs'),
            style: Theme.of(context).textTheme.titleLarge),
        for (final lab in labsCatalog())
          card(
              context,
              ListTile(
                leading: Icon(lab.icon),
                title: Text(lab.title),
                subtitle: Text(
                    '${lab.desc}${lab.advanced && !store.planAtLeast(p, 'student') ? '\n🔒 ${store.tr('خطة طالب فأعلى', 'Student plan+')}' : ''}${(p['labsDone'] as Map).containsKey(lab.id) ? '\n✓ ${(p['labsDone'] as Map)[lab.id]}/100' : ''}'),
                trailing: const Icon(Icons.arrow_forward_ios),
                onTap: () {
                  if (lab.advanced && !store.planAtLeast(p, 'student')) {
                    snack(
                        context,
                        store.tr('رقِّ خطتك من «المزيد ← الخطط»',
                            'Upgrade in More → Plans'));
                    return;
                  }
                  push(context, lab.page());
                },
              )),
        const Divider(),
        Text(store.tr('محرر الكود والتحديات', 'Code editor & challenges'),
            style: Theme.of(context).textTheme.titleLarge),
        card(
            context,
            ListTile(
              leading: const Icon(Icons.code),
              title: Text(store.tr('محرر الكود والمقتطفات', 'Editor & snippets')),
              subtitle: Text(store.tr(
                  'اكتب واحفظ أكوادك؛ التحديات تُفحص آلياً دون تنفيذ (موضّح داخلها)',
                  'Write & save code; challenges auto-checked, not executed')),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () => push(context, const CodeScreen()),
            )),
      ]),
    );
  }
}

class LessonScreen extends StatefulWidget {
  final Track track;
  const LessonScreen({super.key, required this.track});
  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  final answerC = TextEditingController();
  RubricResult? result;
  bool harder = false;

  Future<void> submit() async {
    final p = store.profile!;
    final r = scoreReport(answerC.text, widget.track.concepts);
    recordAttempt(p, 'lesson', widget.track.ar, r.total);
    (p['lessonsDone'] as Map)[widget.track.id] =
        max(((p['lessonsDone'] as Map)[widget.track.id] as num? ?? 0).toInt(),
            r.total);
    final mastery = p['mastery'] as Map;
    mastery[widget.track.id] =
        max((mastery[widget.track.id] as num? ?? 0).toInt(), r.total);
    await store.save();
    setState(() => result = r);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.track;
    return Scaffold(
      appBar: AppBar(title: Text('${t.icon} ${t.ar}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(t.skills.join(' • ')),
        card(
            context,
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('1) ${store.tr('المفهوم', 'Concept')}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(t.concept),
            ])),
        card(
            context,
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('2) ${store.tr('مثال محلول', 'Worked example')}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(t.example),
            ])),
        card(
            context,
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  '3) ${harder ? store.tr('حالة أصعب', 'Harder case') : store.tr('حالة تطبيقية — حلّها بنفسك', 'Applied case')}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(harder ? t.harderCase : t.appliedCase),
            ])),
        TextField(
          controller: answerC,
          maxLines: 7,
          decoration: InputDecoration(
              border: const OutlineInputBorder(),
              hintText: store.tr('اكتب تحليلك وحلك وخطواتك...',
                  'Write your analysis & solution...')),
        ),
        const SizedBox(height: 8),
        FilledButton(
            onPressed: submit,
            child: Text(store.tr('تصحيح إجابتي', 'Grade my answer'))),
        if (result != null) ...[
          rubricWidget(context, result!, t.model),
          if (!harder)
            OutlinedButton(
                onPressed: () => setState(() {
                      harder = true;
                      result = null;
                      answerC.clear();
                    }),
                child: Text(store.tr('الحالة الأصعب', 'Harder case'))),
        ],
      ]),
    );
  }
}

class LabDef {
  final String id, title, desc;
  final IconData icon;
  final bool advanced;
  final Widget Function() page;
  const LabDef(this.id, this.title, this.desc, this.icon, this.page,
      {this.advanced = false});
}

List<LabDef> labsCatalog() => [
      LabDef('subnet', 'مختبر الشبكات الفرعية VLSM',
          'حاسبة Subnet حقيقية وتقسيم VLSM مع تحقق', Icons.hub,
          () => const SubnetLab()),
      LabDef('dnsdhcp', 'مختبر DNS/DHCP',
          'سيناريو تشخيص أعطال العناوين والأسماء', Icons.dns,
          () => const DnsLab()),
      LabDef('password', 'مختبر سياسة كلمات المرور',
          'فحص قوة وسياسة دفاعية (لا تُحفظ كلمة المرور)', Icons.password,
          () => const PasswordLab()),
      LabDef('backup', 'مختبر خطة النسخ الاحتياطي',
          'ابنِ خطة نسخ واستعادة وقيّمها', Icons.backup,
          () => const BackupLab()),
      LabDef('logs', 'مختبر تحليل السجلات',
          'ابحث وصفِّ سجلات حقيقية العينة وحدّد السبب', Icons.article,
          () => const LogLab(), advanced: true),
      LabDef('sql', 'مختبر SQL',
          'استعلامات SELECT حقيقية على جداول عينة', Icons.storage,
          () => const SqlLab(), advanced: true),
    ];

Future<void> completeLab(
    BuildContext ctx, String id, String title, int score) async {
  final p = store.profile!;
  recordAttempt(p, 'lab', title, score);
  (p['labsDone'] as Map)[id] =
      max(((p['labsDone'] as Map)[id] as num? ?? 0).toInt(), score);
  final mastery = p['mastery'] as Map;
  mastery['lab:$id'] = max((mastery['lab:$id'] as num? ?? 0).toInt(), score);
  await store.save();
}

class SubnetLab extends StatefulWidget {
  const SubnetLab({super.key});
  @override
  State<SubnetLab> createState() => _SubnetLabState();
}

class _SubnetLabState extends State<SubnetLab> {
  final ipC = TextEditingController(text: '192.168.10.35');
  final prefixC = TextEditingController(text: '26');
  final vlsmC = TextEditingController(text: '50,20,10');
  String out = '';
  final answerC = TextEditingController();
  RubricResult? result;

  void calc() {
    final prefix = int.tryParse(prefixC.text.trim());
    if (prefix == null) {
      setState(() => out = 'أدخل Prefix رقمياً 0-32');
      return;
    }
    final info = subnetCalc(ipC.text.trim(), prefix);
    if (info == null) {
      setState(() => out = 'عنوان IP أو Prefix غير صالح');
      return;
    }
    final reqs = vlsmC.text
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .toList();
    final alloc = vlsm(info.network, prefix, reqs);
    setState(() {
      out = 'الشبكة: ${info.network}/${info.prefix}\n'
          'القناع: ${info.mask}\nالبث: ${info.broadcast}\n'
          'أول جهاز: ${info.firstHost} — آخر جهاز: ${info.lastHost}\n'
          'عناوين صالحة: ${info.usableHosts} من ${info.totalHosts}\n\n'
          'VLSM لطلبات ${reqs.join(', ')}:\n'
          '${alloc == null ? 'لا تتسع الشبكة لهذه الطلبات' : alloc.map((a) => '• ${a['hosts']} جهازاً ← ${a['network']}/${a['prefix']} (صالح ${a['usable']}) بث ${a['broadcast']}').join('\n')}';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مختبر VLSM')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'المهمة: احسب شبكة 192.168.10.35/26 ثم قسّمها VLSM لأقسام تحتاج 50 و20 و10 أجهزة، واشرح نتيجتك.'),
        TextField(
            controller: ipC,
            decoration: const InputDecoration(labelText: 'IP')),
        TextField(
            controller: prefixC,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Prefix /')),
        TextField(
            controller: vlsmC,
            decoration: const InputDecoration(
                labelText: 'طلبات VLSM (أجهزة، مفصولة بفواصل)')),
        FilledButton(onPressed: calc, child: const Text('احسب')),
        if (out.isNotEmpty) card(context, SelectableText(out)),
        TextField(
            controller: answerC,
            maxLines: 5,
            decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'اشرح: الشبكة، البث، الصالح، وتوزيع الأقسام...')),
        FilledButton(
            onPressed: () async {
              final r = scoreReport(
                  answerC.text,
                  c2(['شبكة|network', 'بث|broadcast', 'صالح|usable',
                    'vlsm|تقسيم', 'قناع|mask', 'قسم|أقسام']));
              await completeLab(context, 'subnet', 'مختبر VLSM', r.total);
              setState(() => result = r);
            },
            child: const Text('تقديم الشرح للتصحيح')),
        if (result != null)
          rubricWidget(context, result!,
              '192.168.10.35/26: الشبكة 192.168.10.0، القناع 255.255.255.192، البث 192.168.10.63، الصالح 62. VLSM: ‏50 جهازاً /26، ثم 20 جهازاً /27، ثم 10 أجهزة /28 مع محاذاة حدود الكتل.'),
      ]),
    );
  }
}

class DnsLab extends StatefulWidget {
  const DnsLab({super.key});
  @override
  State<DnsLab> createState() => _DnsLabState();
}

class _DnsLabState extends State<DnsLab> {
  final checks = <String, bool>{
    'ping للبوابة ناجح': false,
    'ping 8.8.8.8 ناجح': false,
    'ping بالاسم يفشل': false,
    'nslookup يفشل': false,
  };
  final answerC = TextEditingController();
  RubricResult? result;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مختبر DNS/DHCP')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'السيناريو: موظفون لا يفتحون المواقع بالأسماء. نفّذ الفحوصات التالية ذهنياً وعلّم نتائجها كما وجدها الفني، ثم اكتب السبب والحل.'),
        for (final e in checks.entries)
          CheckboxListTile(
            value: e.value,
            onChanged: (v) => setState(() => checks[e.key] = v ?? false),
            title: Text(e.key),
          ),
        TextField(
            controller: answerC,
            maxLines: 6,
            decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'السبب الجذري... الفحص... الحل... التوثيق...')),
        FilledButton(
            onPressed: () async {
              var r = scoreReport(
                  answerC.text,
                  c2(['dns', 'dhcp', 'nslookup', 'خادم|server',
                    'إعدادات|config', 'توثيق']));
              final checked = checks.values.where((v) => v).length;
              final bonus = checked >= 3 ? 0 : -15;
              final total = (r.total + bonus).clamp(0, 100);
              await completeLab(context, 'dnsdhcp', 'مختبر DNS/DHCP', total);
              setState(() => result = r);
              if (mounted) {
                snack(context, 'درجة المختبر: $total/100');
              }
            },
            child: const Text('تقديم')),
        if (result != null)
          rubricWidget(context, result!,
              'نجاح ping بالرقم وفشله بالاسم + فشل nslookup = مشكلة DNS: فحص خادم DNS الموزع عبر DHCP، تجربة خادم بديل، إصلاح إعداد DHCP، مسح ذاكرة DNS، اختبار، وتوثيق.'),
      ]),
    );
  }
}

class PasswordLab extends StatefulWidget {
  const PasswordLab({super.key});
  @override
  State<PasswordLab> createState() => _PasswordLabState();
}

class _PasswordLabState extends State<PasswordLab> {
  final pwC = TextEditingController();
  bool mfa = false, reuse = false;
  PolicyResult? result;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مختبر سياسة كلمات المرور')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'مختبر دفاعي: اختبر كلمة مرور تجريبية (لا تدخل كلمتك الحقيقية، ولا تُحفظ هنا).'),
        TextField(
            controller: pwC,
            obscureText: true,
            decoration:
                const InputDecoration(labelText: 'كلمة مرور تجريبية')),
        SwitchListTile(
            value: mfa,
            onChanged: (v) => setState(() => mfa = v),
            title: const Text('التحقق بخطوتين MFA مفعّل')),
        SwitchListTile(
            value: reuse,
            onChanged: (v) => setState(() => reuse = v),
            title: const Text('مُعاد استخدامها في مواقع أخرى')),
        FilledButton(
            onPressed: () async {
              final r =
                  checkPasswordPolicy(pwC.text, mfa: mfa, reuse: reuse);
              await completeLab(
                  context, 'password', 'مختبر كلمات المرور', r.score);
              setState(() => result = r);
            },
            child: const Text('افحص السياسة')),
        if (result != null)
          card(
              context,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('القوة: ${result!.score}/100',
                    style: Theme.of(context).textTheme.titleLarge),
                LinearProgressIndicator(value: result!.score / 100),
                for (final g in result!.good) Text('✓ $g'),
                for (final i in result!.issues) Text('⚠ $i'),
              ])),
      ]),
    );
  }
}

class BackupLab extends StatefulWidget {
  const BackupLab({super.key});
  @override
  State<BackupLab> createState() => _BackupLabState();
}

class _BackupLabState extends State<BackupLab> {
  String freq = 'يومي';
  bool offsite = false, testRestore = false, alerts = false, encrypt = false;
  final answerC = TextEditingController();
  RubricResult? result;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مختبر النسخ الاحتياطي')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('ابنِ خطة نسخ احتياطي لشركة صغيرة ثم اشرحها.'),
        DropdownButton<String>(
          value: freq,
          items: ['يومي', 'أسبوعي', 'شهري']
              .map((e) => DropdownMenuItem(value: e, child: Text('تكرار: $e')))
              .toList(),
          onChanged: (v) => setState(() => freq = v!),
        ),
        SwitchListTile(
            value: offsite,
            onChanged: (v) => setState(() => offsite = v),
            title: const Text('نسخة خارج الموقع / سحابية')),
        SwitchListTile(
            value: testRestore,
            onChanged: (v) => setState(() => testRestore = v),
            title: const Text('اختبار استعادة دوري')),
        SwitchListTile(
            value: alerts,
            onChanged: (v) => setState(() => alerts = v),
            title: const Text('تنبيهات عند فشل النسخ')),
        SwitchListTile(
            value: encrypt,
            onChanged: (v) => setState(() => encrypt = v),
            title: const Text('تشفير النسخ')),
        TextField(
            controller: answerC,
            maxLines: 5,
            decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'اشرح خطتك: ماذا، متى، أين، الاستعادة...')),
        FilledButton(
            onPressed: () async {
              final r = scoreReport(
                  answerC.text,
                  c2(['يومي|جدولة', 'خارج الموقع|سحابي|offsite',
                    'استعادة|restore', 'تنبيه|alert', 'تشفير|encrypt',
                    'احتفاظ|retention']));
              var total = r.total;
              total += [offsite, testRestore, alerts, encrypt]
                      .where((v) => v)
                      .length *
                  3;
              if (freq != 'يومي') total -= 10;
              total = total.clamp(0, 100);
              await completeLab(context, 'backup', 'مختبر النسخ الاحتياطي', total);
              setState(() => result = r);
              if (mounted) snack(context, 'درجة المختبر: $total/100');
            },
            child: const Text('تقديم الخطة')),
        if (result != null)
          rubricWidget(context, result!,
              'قاعدة 3-2-1: ثلاث نسخ، على وسيطين، واحدة خارج الموقع؛ نسخ يومي للحرج، احتفاظ متدرج، تشفير، تنبيه فشل فوري، واختبار استعادة شهري موثق.'),
      ]),
    );
  }
}

class LogLab extends StatefulWidget {
  const LogLab({super.key});
  @override
  State<LogLab> createState() => _LogLabState();
}

class _LogLabState extends State<LogLab> {
  final searchC = TextEditingController();
  String level = 'ALL';
  final answerC = TextEditingController();
  RubricResult? result;

  @override
  Widget build(BuildContext context) {
    final q = searchC.text.toLowerCase();
    final lines = sampleLogs.where((l) {
      return (level == 'ALL' || l.contains(level)) &&
          (q.isEmpty || l.toLowerCase().contains(q));
    }).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('مختبر تحليل السجلات')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'ابحث وصفِّ السجلات، حدّد النمط والسبب الجذري، واكتب تقريرك.'),
        TextField(
            controller: searchC,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
                labelText: 'بحث في السجلات', prefixIcon: Icon(Icons.search))),
        Wrap(spacing: 6, children: [
          for (final l in ['ALL', 'INFO', 'WARN', 'ERROR', 'CRITICAL'])
            ChoiceChip(
                label: Text(l),
                selected: level == l,
                onSelected: (_) => setState(() => level = l)),
        ]),
        card(
            context,
            Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${lines.length} سطراً'),
                  for (final l in lines)
                    Text(l,
                        style: TextStyle(
                            fontFamily: 'monospace',
                            color: l.contains('CRITICAL') ||
                                    l.contains('ERROR')
                                ? Colors.red
                                : null)),
                ])),
        TextField(
            controller: answerC,
            maxLines: 6,
            decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'النمط... السبب الجذري... الإجراء الفوري والوقائي...')),
        FilledButton(
            onPressed: () async {
              final r = scoreReport(
                  answerC.text,
                  c2(['قرص|disk', 'قاعدة البيانات|database', 'امتلاء|full',
                    'تنبيه|alert', 'حذف|تنظيف|توسيع', 'مراقبة|monitor']));
              await completeLab(context, 'logs', 'مختبر السجلات', r.total);
              setState(() => result = r);
            },
            child: const Text('تقديم التحليل')),
        if (result != null)
          rubricWidget(context, result!,
              'النمط: استخدام القرص يتصاعد 82% ثم 91% حتى الامتلاء، وأخطاء قاعدة البيانات أعراض لا سبب. الإجراء: تحرير مساحة آمن، توسيع القرص، تدوير سجلات، تنبيه عند 80%، ومراقبة اتجاه النمو.'),
      ]),
    );
  }
}

class SqlLab extends StatefulWidget {
  const SqlLab({super.key});
  @override
  State<SqlLab> createState() => _SqlLabState();
}

class _SqlLabState extends State<SqlLab> {
  final qC = TextEditingController(
      text: "SELECT name, salary FROM employees WHERE dept = 'IT' ORDER BY salary DESC");
  SqlResult? result;
  int solved = 0;
  final tasks = [
    'اعرض أسماء ورواتب موظفي IT مرتبة تنازلياً بالراتب',
    'اعرض التذاكر المفتوحة ذات الأولوية أكبر من 2',
    'اعرض عدد الموظفين COUNT(*)',
  ];

  void run() => setState(() => result = runSql(qC.text, sqlDb));

  Future<void> grade() async {
    final q = qC.text.toLowerCase();
    var score = 0;
    if (q.contains('select')) score += 25;
    if (q.contains('where')) score += 25;
    if (q.contains('order by')) score += 20;
    if (result != null && result!.error == null && result!.rows.isNotEmpty) {
      score += 30;
    }
    solved++;
    await completeLab(context, 'sql', 'مختبر SQL', score.clamp(0, 100));
    if (mounted) snack(context, 'درجة استعلامك: ${score.clamp(0, 100)}/100');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مختبر SQL')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'محرك SQL حقيقي صغير على جداول عينة: employees(id,name,dept,salary) وtickets(id,title,status,priority). يدعم SELECT/WHERE/AND/ORDER BY/LIMIT/COUNT(*).'),
        for (final t in tasks) Text('• $t'),
        TextField(
            controller: qC,
            maxLines: 3,
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: const InputDecoration(border: OutlineInputBorder())),
        Row(children: [
          FilledButton(onPressed: run, child: const Text('تنفيذ الاستعلام')),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: grade, child: const Text('تقييم وحفظ')),
        ]),
        if (result != null)
          card(
              context,
              result!.error != null
                  ? Text('خطأ: ${result!.error}',
                      style: const TextStyle(color: Colors.red))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(result!.columns.join(' | '),
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        const Divider(),
                        for (final r in result!.rows) Text(r.join(' | ')),
                        Text('${result!.rows.length} صفاً'),
                      ],
                    )),
      ]),
    );
  }
}

// ---------------- Code editor & challenges ----------------
class CodeScreen extends StatefulWidget {
  const CodeScreen({super.key});
  @override
  State<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends State<CodeScreen> {
  final codeC = TextEditingController(
      text: '// اكتب كودك هنا\nfunction hello() {\n  return "TECHNOVA";\n}');
  final titleC = TextEditingController(text: 'مقتطف جديد');
  Challenge? active;
  CodeCheck? check;
  bool showModel = false;

  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    return Scaffold(
      appBar: AppBar(title: Text(store.tr('محرر الكود', 'Code Editor'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        card(
            context,
            Text(store.tr(
                'بصراحة: دون إنترنت لا ننفّذ JavaScript/Python فعلياً داخل التطبيق؛ التحديات تُفحص آلياً بفحص بنية الكود والعناصر المطلوبة (Auto-check) وليس تنفيذاً، ولن نعرض مخرجات وهمية.',
                'Honest note: offline JS/Python is auto-checked (structure), not executed. No fake output.'))),
        Text(store.tr('التحديات', 'Challenges'),
            style: Theme.of(context).textTheme.titleLarge),
        for (final ch in challenges)
          card(
              context,
              ListTile(
                leading: const Icon(Icons.terminal),
                title: Text('${ch.lang} — ${ch.title}'),
                subtitle: Text(
                    '${ch.task}${ch.advanced && !store.planAtLeast(p, 'student') ? '\n🔒 خطة طالب فأعلى' : ''}${(p['challengesDone'] as Map).containsKey(ch.id) ? '\n✓ ${(p['challengesDone'] as Map)[ch.id]}/100' : ''}'),
                onTap: () {
                  if (ch.advanced && !store.planAtLeast(p, 'student')) {
                    snack(context, 'رقِّ خطتك من «المزيد ← الخطط»');
                    return;
                  }
                  setState(() {
                    active = ch;
                    codeC.text = ch.starter;
                    check = null;
                    showModel = false;
                  });
                },
              )),
        if (active != null)
          Text('${store.tr('التحدي الحالي', 'Current')}: ${active!.title}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
        TextField(
            controller: titleC,
            decoration:
                InputDecoration(labelText: store.tr('عنوان المقتطف', 'Title'))),
        TextField(
          controller: codeC,
          maxLines: 12,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        Row(children: [
          FilledButton.icon(
            icon: const Icon(Icons.save),
            label: Text(store.tr('حفظ مقتطف', 'Save snippet')),
            onPressed: () async {
              (p['snippets'] as List).add({
                'title': titleC.text,
                'code': codeC.text,
                'date': DateTime.now().toIso8601String().substring(0, 10),
              });
              await store.save();
              setState(() {});
              if (mounted) snack(context, store.tr('حُفظ', 'Saved'));
            },
          ),
          const SizedBox(width: 8),
          if (active != null)
            FilledButton.icon(
              icon: const Icon(Icons.fact_check),
              label: Text(store.tr('فحص الحل', 'Auto-check')),
              onPressed: () async {
                final r = checkCode(codeC.text, active!.required,
                    forbidden: active!.forbidden);
                recordAttempt(p, 'code', active!.title, r.score);
                (p['challengesDone'] as Map)[active!.id] = max(
                    ((p['challengesDone'] as Map)[active!.id] as num? ?? 0)
                        .toInt(),
                    r.score);
                final mastery = p['mastery'] as Map;
                mastery['programming'] =
                    max((mastery['programming'] as num? ?? 0).toInt(), r.score);
                await store.save();
                setState(() => check = r);
              },
            ),
        ]),
        if (check != null)
          card(
              context,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('نتيجة الفحص الآلي: ${check!.score}/100',
                    style: Theme.of(context).textTheme.titleLarge),
                for (final s in check!.passed) Text('✓ $s'),
                for (final s in check!.failed) Text('✗ $s'),
                OutlinedButton(
                    onPressed: () => setState(() => showModel = true),
                    child: const Text('عرض الحل النموذجي (بعد المحاولة)')),
                if (showModel)
                  SelectableText(active!.model,
                      style: const TextStyle(fontFamily: 'monospace')),
              ])),
        const Divider(),
        Text(store.tr('مقتطفاتي المحفوظة', 'My snippets'),
            style: Theme.of(context).textTheme.titleLarge),
        for (final s in (p['snippets'] as List).reversed)
          card(
              context,
              ListTile(
                title: Text((s as Map)['title'] as String),
                subtitle: Text('${s['date']}'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete),
                  onPressed: () async {
                    (p['snippets'] as List).remove(s);
                    await store.save();
                    setState(() {});
                  },
                ),
                onTap: () => setState(() {
                  codeC.text = s['code'] as String;
                  titleC.text = s['title'] as String;
                }),
              )),
      ]),
    );
  }
}

// ---------------- AI Manager chat (on-device mentor) ----------------
class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key});
  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  Persona persona = personas.first;
  final msgC = TextEditingController();

  String reply(String input) {
    final p = store.profile!;
    final t = input.toLowerCase();
    final open = (p['tickets'] as List)
        .where((x) => (x as Map)['status'] == 'open')
        .length;
    final weak = (p['mastery'] as Map)
        .entries
        .where((e) => (e.value as num) < 70)
        .map((e) => e.key)
        .take(2)
        .join('، ');
    if (t.contains('تذكرة') || t.contains('ticket') || t.contains('بلاغ')) {
      return 'عندك $open تذاكر مفتوحة. قبل الحل اسأل نفسك: ما النطاق؟ فرد أم قسم أم الكل؟ ما الدليل؟ جرّب فرضية واحدة ووثّق. لن أعطيك الحل قبل محاولتك — اكتب تقريرك في التذكرة وسأصححه.';
    }
    if (t.contains('ترقية') || t.contains('مستوى') || t.contains('promotion')) {
      return 'مستواك الآن ${careerLevels[levelOf(p)]}، متوسطك ${avgScore(p).toStringAsFixed(0)}/100، مهارات متقنة ${masteredCount(p)}، مشاريع ${projectsDone(p)}. الترقية تحتاج إثبات كفاءة: دروس ومختبرات ومشاريع بدرجات عالية، لا نقاط فقط.';
    }
    if (t.contains('مقابلة') || t.contains('interview')) {
      return 'لنتمرن: عرّف بنفسك في دقيقة، ثم اشرح أصعب عطل شخّصته: النطاق، الأدلة، الأدوات، السبب، الحل، وما تعلمته. أجب هنا وسأقيّم إجابتك.';
    }
    if (t.contains('شبكة') || t.contains('dns') || t.contains('dhcp')) {
      return 'تشخيص شبكة منهجي: ping للبوابة، ثم ping برقم خارجي، ثم ping بالاسم. أي خطوة تفشل؟ إجابتك تحدد إن كانت المشكلة محلية أم توجيهاً أم DNS.';
    }
    if (t.contains('كلمة مرور') || t.contains('أمن') || t.contains('security')) {
      return 'أمنياً: أقل امتياز، MFA، تحديثات، نسخ احتياطي مختبر. ما الخطر الأكبر في شركتك الآن برأيك؟ ولماذا؟';
    }
    if (t.contains('مشروع')) {
      return 'اختر مشروعاً من «المزيد ← المشاريع»، أكمل مراحله، وسلّم تقريراً يغطي متطلباته؛ سأقيّمه بمعايير واضحة.';
    }
    if (input.trim().length > 120) {
      return 'قرأت تحليلك. نقاط قوة: التفصيل. الآن اسأل: ما الدليل الذي يؤكد سببك؟ وما البديل الذي استبعدته؟ أضف ذلك لتقريرك ثم قدّمه للتصحيح الرسمي.';
    }
    return 'أنا ${persona.name} (${persona.role}). ${weak.isNotEmpty ? 'لاحظت أن $weak يحتاج تقوية. ' : ''}اسألني عن تذكرة، شبكة، أمن، مشروع، مقابلة أو ترقية، أو اكتب تحليلك وسأوجّهك بأسئلة دون كشف الحل قبل محاولتك.';
  }

  Future<void> send() async {
    final text = msgC.text.trim();
    if (text.isEmpty) return;
    final p = store.profile!;
    (p['messages'] as List)
        .add({'from': p['name'], 'text': text, 'mine': true});
    (p['messages'] as List).add({
      'from': '${persona.name} — ${persona.role}',
      'text': reply(text),
      'mine': false,
    });
    msgC.clear();
    await store.save();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    final msgs = (p['messages'] as List).reversed.toList();
    return Scaffold(
      appBar: AppBar(title: Text(store.tr('المدير AI', 'AI Manager'))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final per in personas)
                  Padding(
                    padding: const EdgeInsets.all(3),
                    child: ChoiceChip(
                      label: Text(per.role),
                      selected: persona == per,
                      onSelected: (_) => setState(() => persona = per),
                    ),
                  ),
              ]),
            ),
            Text(
                '${persona.name} • ${persona.style}\n${store.tr('مرشد يعمل على جهازك دون إنترنت (قواعد ذكية محلية، ليس ذكاءً سحابياً) ويتذكر تقدمك وأخطاءك.', 'On-device mentor, no cloud AI.')}',
                style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            reverse: true,
            padding: const EdgeInsets.all(12),
            itemCount: msgs.length,
            itemBuilder: (ctx, i) {
              final m = msgs[i] as Map;
              final mine = m['mine'] == true;
              return Align(
                alignment:
                    mine ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.all(12),
                  constraints: const BoxConstraints(maxWidth: 320),
                  decoration: BoxDecoration(
                    color: mine
                        ? Theme.of(ctx).colorScheme.primaryContainer
                        : Theme.of(ctx).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m['from'] as String,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        Text(m['text'] as String),
                      ]),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: msgC,
                decoration: InputDecoration(
                    hintText: store.tr(
                        'اكتب لمديرك...', 'Message your manager...'),
                    border: const OutlineInputBorder()),
                onSubmitted: (_) => send(),
              ),
            ),
            IconButton(icon: const Icon(Icons.send), onPressed: send),
          ]),
        ),
      ]),
    );
  }
}

// ---------------- More: projects, evaluation, portfolio, plans, admin, settings
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    Widget tile(IconData icon, String title, String sub, Widget page) =>
        card(
            context,
            ListTile(
              leading: Icon(icon),
              title: Text(title),
              subtitle: Text(sub),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () => push(context, page),
            ));
    return Scaffold(
      appBar: AppBar(title: Text(store.tr('المزيد', 'More'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        tile(Icons.folder_special, store.tr('المشاريع', 'Projects'),
            store.tr('مشاريع محاكاة بمراحل وتسليم وتقييم', 'Simulated projects'),
            const ProjectsScreen()),
        tile(Icons.analytics, store.tr('مركز التقييم والترقيات', 'Evaluation & promotions'),
            '${careerLevels[levelOf(p)]} • ${avgScore(p).toStringAsFixed(0)}/100',
            const EvaluationScreen()),
        tile(Icons.work, store.tr('محفظة الأعمال والشهادة', 'Portfolio & certificate'),
            store.tr('إنجازاتك الفعلية وشهادة مهاراتك', 'Your real achievements'),
            const PortfolioScreen()),
        tile(Icons.workspace_premium, store.tr('الخطط', 'Plans'),
            '${store.tr('خطتك', 'Your plan')}: ${p['plan']}',
            const PlansScreen()),
        if (p['role'] == 'admin')
          tile(Icons.admin_panel_settings, store.tr('لوحة الإدارة', 'Admin'),
              store.tr('مستخدمون ومحتوى وإحصائيات محلية', 'Users, content, stats'),
              const AdminScreen()),
        tile(Icons.settings, store.tr('الإعدادات', 'Settings'),
            store.tr('لغة، مظهر، تصدير/استيراد، إعادة تعيين', 'Language, theme, export/import'),
            const SettingsScreen()),
      ]),
    );
  }
}

class ProjectsScreen extends StatelessWidget {
  const ProjectsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    return Scaffold(
      appBar: AppBar(title: Text(store.tr('المشاريع', 'Projects'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (final pr in projects)
          card(
              context,
              ListTile(
                leading: const Icon(Icons.folder_special),
                title: Text(pr.title),
                subtitle: Text(
                    '${pr.brief}${pr.advanced && !store.planAtLeast(p, 'student') ? '\n🔒 خطة طالب فأعلى' : ''}${(p['projects'] as Map).containsKey(pr.id) ? '\n✓ ${((p['projects'] as Map)[pr.id] as Map)['score']}/100' : ''}'),
                trailing: const Icon(Icons.arrow_forward_ios),
                onTap: () {
                  if (pr.advanced && !store.planAtLeast(p, 'student')) {
                    snack(context, 'رقِّ خطتك من «المزيد ← الخطط»');
                    return;
                  }
                  push(context, ProjectDetail(project: pr));
                },
              )),
      ]),
    );
  }
}

class ProjectDetail extends StatefulWidget {
  final Project project;
  const ProjectDetail({super.key, required this.project});
  @override
  State<ProjectDetail> createState() => _ProjectDetailState();
}

class _ProjectDetailState extends State<ProjectDetail> {
  final done = <int>{};
  final deliverC = TextEditingController();
  RubricResult? result;

  @override
  Widget build(BuildContext context) {
    final pr = widget.project;
    return Scaffold(
      appBar: AppBar(title: Text(pr.title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        card(context, Text(pr.brief)),
        Text(store.tr('المراحل', 'Milestones'),
            style: Theme.of(context).textTheme.titleMedium),
        for (var i = 0; i < pr.milestones.length; i++)
          CheckboxListTile(
            value: done.contains(i),
            onChanged: (v) => setState(
                () => v == true ? done.add(i) : done.remove(i)),
            title: Text(pr.milestones[i]),
          ),
        TextField(
            controller: deliverC,
            maxLines: 8,
            decoration: InputDecoration(
                border: const OutlineInputBorder(),
                hintText: store.tr(
                    'تقرير التسليم: المتطلبات، التصميم، التنفيذ، الاختبار، التوثيق...',
                    'Deliverable report...'))),
        FilledButton(
            onPressed: () async {
              final p = store.profile!;
              final r = scoreReport(deliverC.text, pr.concepts);
              var total = (r.total * 0.8 +
                      (done.length / pr.milestones.length) * 20)
                  .round()
                  .clamp(0, 100);
              recordAttempt(p, 'project', pr.title, total);
              (p['projects'] as Map)[pr.id] = {
                'score': total,
                'milestones': done.length,
                'date': DateTime.now().toIso8601String().substring(0, 10),
              };
              await store.save();
              setState(() => result = r);
              if (mounted) snack(context, 'درجة المشروع: $total/100');
            },
            child: Text(store.tr('تسليم المشروع للتقييم', 'Submit project'))),
        if (result != null)
          rubricWidget(context, result!,
              'مشروع قوي يغطي: ${pr.milestones.join('، ')} مع اختبار وتوثيق وقرارات مبررة بالمخاطر والتكلفة.'),
      ]),
    );
  }
}

class EvaluationScreen extends StatelessWidget {
  const EvaluationScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    final lvl = levelOf(p);
    final attempts = (p['attempts'] as List).reversed.toList();
    return Scaffold(
      appBar: AppBar(
          title: Text(store.tr('التقييم والترقيات', 'Evaluation'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        card(
            context,
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(careerLevels[lvl],
                  style: Theme.of(context).textTheme.headlineSmall),
              LinearProgressIndicator(value: (lvl + 1) / careerLevels.length),
              Text(
                  '${store.tr('متوسط', 'Avg')}: ${avgScore(p).toStringAsFixed(1)}/100 • ${store.tr('محاولات', 'Attempts')}: ${attempts.length} • ${store.tr('مهارات متقنة', 'Mastered')}: ${masteredCount(p)} • ${store.tr('مشاريع', 'Projects')}: ${projectsDone(p)} • ${store.tr('تذاكر محلولة', 'Resolved')}: ${ticketsResolved(p)}'),
              const SizedBox(height: 8),
              for (var i = 0; i < careerLevels.length; i++)
                Row(children: [
                  Icon(i <= lvl ? Icons.check_circle : Icons.lock,
                      size: 18,
                      color: i <= lvl ? Colors.green : null),
                  const SizedBox(width: 6),
                  Text(careerLevels[i]),
                ]),
              Text(store.tr(
                  'الترقية تتطلب محاولات ومتوسطاً ومهارات ومشاريع وتذاكر مثبتة معاً.',
                  'Promotion requires proven attempts, average, mastery, projects and tickets.')),
            ])),
        Text(store.tr('إتقان المهارات', 'Skill mastery'),
            style: Theme.of(context).textTheme.titleLarge),
        if ((p['mastery'] as Map).isEmpty)
          Text(store.tr('لا بيانات بعد — أكمل درساً أو مختبراً.', 'No data yet.')),
        for (final e in (p['mastery'] as Map).entries)
          Row(children: [
            SizedBox(width: 140, child: Text('${e.key}')),
            Expanded(
                child: LinearProgressIndicator(
                    value: ((e.value as num) / 100).clamp(0, 1).toDouble())),
            SizedBox(width: 48, child: Text(' ${e.value}')),
          ]),
        const Divider(),
        Text(store.tr('سجل الدرجات', 'Score history'),
            style: Theme.of(context).textTheme.titleLarge),
        for (final a in attempts.take(30))
          ListTile(
            leading: Icon((a as Map)['score'] >= 70
                ? Icons.check_circle
                : Icons.info),
            title: Text('${a['title']}'),
            subtitle: Text('${a['kind']} • ${a['date']}'),
            trailing: Text('${a['score']}/100'),
          ),
      ]),
    );
  }
}

String portfolioText(Map p) {
  final comp = store.companyOf(p);
  final buf = StringBuffer()
    ..writeln('TECHNOVA — Portfolio')
    ..writeln('الاسم: ${p['name']}')
    ..writeln('الشركة الافتراضية: ${comp?.ar ?? '-'}')
    ..writeln('المستوى المهني: ${careerLevels[levelOf(p)]}')
    ..writeln('متوسط التقييم: ${avgScore(p).toStringAsFixed(1)}/100')
    ..writeln('تذاكر محلولة: ${ticketsResolved(p)}')
    ..writeln('\nالمهارات المتقنة (70+):');
  (p['mastery'] as Map).forEach((k, v) {
    if ((v as num) >= 70) buf.writeln('- $k: $v/100');
  });
  buf.writeln('\nالمشاريع:');
  (p['projects'] as Map).forEach((k, v) {
    buf.writeln('- $k: ${(v as Map)['score']}/100');
  });
  buf.writeln('\nالمختبرات: ${(p['labsDone'] as Map).length}');
  buf.writeln('تحديات الكود: ${(p['challengesDone'] as Map).length}');
  buf.writeln('\nشهادة إتمام تدريب TECHNOVA (محاكاة مهنية دون إنترنت)');
  buf.writeln('تُمنح لمن أثبت المهارات أعلاه بالتقييم العملي.');
  return buf.toString();
}

class PortfolioScreen extends StatelessWidget {
  const PortfolioScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    final text = portfolioText(p);
    final canCert = store.planAtLeast(p, 'professional');
    return Scaffold(
      appBar: AppBar(title: Text(store.tr('محفظة الأعمال', 'Portfolio'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        card(
            context,
            Column(children: [
              const Icon(Icons.workspace_premium,
                  size: 56, color: Color(0xFF0EA5A4)),
              Text(store.tr('شهادة إتمام تدريب TECHNOVA',
                  'TECHNOVA Training Certificate'),
                  style: Theme.of(context).textTheme.titleLarge),
              Text('${p['name']} • ${careerLevels[levelOf(p)]}'),
              Text(store.tr(
                  'مهارات مثبتة بالتقييم العملي، لا بمجرد إنهاء دروس.',
                  'Skills proven by practical assessment.')),
            ])),
        card(context, SelectableText(text)),
        FilledButton.icon(
          icon: const Icon(Icons.copy),
          label: Text(store.tr(
              canCert ? 'نسخ المحفظة/الشهادة للمشاركة' : 'نسخ المحفظة (الشهادة خطة احترافية)',
              'Copy portfolio')),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) {
              snack(context, store.tr('نُسخ إلى الحافظة', 'Copied'));
            }
          },
        ),
      ]),
    );
  }
}

class PlansScreen extends StatelessWidget {
  const PlansScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    return Scaffold(
      appBar: AppBar(title: Text(store.tr('الخطط', 'Plans'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        card(
            context,
            Text(store.tr(
                'اختيار خطة داخل التطبيق فقط — لا دفع حقيقي ولا بطاقات. المسار المجاني حقيقي وقابل للتدريب.',
                'In-app plan selection only — no real payment. Free path is genuinely usable.'))),
        for (final plan in plans)
          card(
              context,
              ListTile(
                leading: Icon(p['plan'] == plan['id']
                    ? Icons.check_circle
                    : Icons.workspace_premium),
                title: Text(store.isAr ? plan['ar']! : plan['en']!),
                subtitle: Text(plan['desc']!),
                trailing: p['plan'] == plan['id']
                    ? Text(store.tr('الحالية', 'Current'))
                    : FilledButton(
                        onPressed: () async {
                          p['plan'] = plan['id'];
                          await store.save();
                          if (context.mounted) {
                            snack(context,
                                '${store.tr('أصبحت خطتك', 'Plan')}: ${plan['ar']}');
                          }
                        },
                        child: Text(store.tr('اختيار', 'Choose')),
                      ),
              )),
        if (p['plan'] == 'institution') const MembersSection(),
      ]),
    );
  }
}

class MembersSection extends StatefulWidget {
  const MembersSection({super.key});
  @override
  State<MembersSection> createState() => _MembersSectionState();
}

class _MembersSectionState extends State<MembersSection> {
  final nameC = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Divider(),
      Text(store.tr('مقاعد المؤسسة', 'Institution seats'),
          style: Theme.of(context).textTheme.titleLarge),
      for (final m in (p['members'] as List))
        ListTile(
          leading: const Icon(Icons.person),
          title: Text((m as Map)['name'] as String),
          subtitle: Text(m['role'] as String),
          trailing: IconButton(
            icon: const Icon(Icons.delete),
            onPressed: () async {
              (p['members'] as List).remove(m);
              await store.save();
              setState(() {});
            },
          ),
        ),
      Row(children: [
        Expanded(
            child: TextField(
                controller: nameC,
                decoration: InputDecoration(
                    labelText: store.tr('اسم العضو', 'Member name')))),
        FilledButton(
            onPressed: () async {
              if (nameC.text.trim().isEmpty) return;
              (p['members'] as List)
                  .add({'name': nameC.text.trim(), 'role': 'student'});
              nameC.clear();
              await store.save();
              setState(() {});
            },
            child: Text(store.tr('إضافة مقعد', 'Add seat'))),
      ]),
    ]);
  }
}

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final compName = TextEditingController();
  final compAbout = TextEditingController();
  final compTicket = TextEditingController();
  final trackName = TextEditingController();
  final trackConcept = TextEditingController();
  final taskTitle = TextEditingController();
  final taskDesc = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final totalAttempts = store.profiles.fold<int>(
        0, (s, p) => s + ((p as Map)['attempts'] as List).length);
    final totalTickets = store.profiles.fold<int>(
        0, (s, p) => s + ((p as Map)['tickets'] as List).length);
    return Scaffold(
      appBar: AppBar(title: Text(store.tr('لوحة الإدارة', 'Admin'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        card(
            context,
            Text(
                '${store.tr('إحصائيات محلية حقيقية', 'Local stats')}\n${store.tr('مستخدمون', 'Users')}: ${store.profiles.length} • ${store.tr('محاولات', 'Attempts')}: $totalAttempts • ${store.tr('تذاكر', 'Tickets')}: $totalTickets\n${store.tr('شركات', 'Companies')}: ${store.allCompanies.length} • ${store.tr('تخصصات', 'Tracks')}: ${store.allTracks.length}')),
        Text(store.tr('المستخدمون', 'Users'),
            style: Theme.of(context).textTheme.titleLarge),
        for (final u in store.profiles)
          card(
              context,
              ListTile(
                title: Text((u as Map)['name'] as String),
                subtitle: Text(
                    '${u['role']} • ${u['plan']} • ${store.tr('متوسط', 'avg')} ${avgScore(u).toStringAsFixed(0)}'),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v.startsWith('role:')) u['role'] = v.substring(5);
                    if (v.startsWith('plan:')) u['plan'] = v.substring(5);
                    await store.save();
                    setState(() {});
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                        value: 'role:student', child: Text('طالب')),
                    const PopupMenuItem(
                        value: 'role:instructor', child: Text('مدرب')),
                    const PopupMenuItem(
                        value: 'role:admin', child: Text('مشرف')),
                    const PopupMenuItem(
                        value: 'plan:free', child: Text('خطة مجانية')),
                    const PopupMenuItem(
                        value: 'plan:student', child: Text('خطة طالب')),
                    const PopupMenuItem(
                        value: 'plan:professional',
                        child: Text('خطة احترافية')),
                    const PopupMenuItem(
                        value: 'plan:institution',
                        child: Text('خطة مؤسسة')),
                  ],
                ),
              )),
        const Divider(),
        Text(store.tr('إضافة شركة (تظهر فوراً في الاختيار)',
            'Add company (appears in selection)'),
            style: Theme.of(context).textTheme.titleMedium),
        TextField(
            controller: compName,
            decoration: const InputDecoration(labelText: 'اسم الشركة')),
        TextField(
            controller: compAbout,
            decoration: const InputDecoration(labelText: 'عن الشركة')),
        TextField(
            controller: compTicket,
            decoration:
                const InputDecoration(labelText: 'عنوان بلاغ نموذجي')),
        FilledButton(
            onPressed: () async {
              if (compName.text.trim().isEmpty) return;
              (store.s['customCompanies'] as List).add({
                'id': 'custom${DateTime.now().millisecondsSinceEpoch}',
                'ar': compName.text.trim(),
                'about': compAbout.text.trim(),
                'depts': ['تقنية المعلومات', 'العمليات'],
                'systems': ['نظام داخلي'],
                'ticketTitle': compTicket.text.trim().isEmpty
                    ? 'بلاغ عام'
                    : compTicket.text.trim(),
                'ticketDesc': 'بلاغ من موظف في ${compName.text.trim()} يحتاج تشخيصاً وتوثيقاً.',
              });
              compName.clear();
              compAbout.clear();
              compTicket.clear();
              await store.save();
              setState(() {});
              if (mounted) snack(context, 'أُضيفت الشركة');
            },
            child: const Text('إضافة شركة')),
        const Divider(),
        Text(store.tr('إضافة تخصص', 'Add specialty'),
            style: Theme.of(context).textTheme.titleMedium),
        TextField(
            controller: trackName,
            decoration: const InputDecoration(labelText: 'اسم التخصص')),
        TextField(
            controller: trackConcept,
            decoration: const InputDecoration(labelText: 'المفهوم الأساسي')),
        FilledButton(
            onPressed: () async {
              if (trackName.text.trim().isEmpty) return;
              (store.s['customTracks'] as List).add({
                'id': 'track${DateTime.now().millisecondsSinceEpoch}',
                'ar': trackName.text.trim(),
                'skills': ['أساسيات', 'تطبيق عملي'],
                'concept': trackConcept.text.trim(),
                'example': 'مثال تطبيقي من المشرف.',
                'applied': 'حالة تطبيقية: طبّق المفهوم واشرح خطواتك وأدلتك وحلك.',
                'harder': 'حالة أصعب: طبّق المفهوم في سياق شركة مختلفة مع مخاطر إضافية.',
                'model': 'فحص منهجي، أدلة، حل موثق ومتابعة.',
              });
              trackName.clear();
              trackConcept.clear();
              await store.save();
              setState(() {});
              if (mounted) snack(context, 'أُضيف التخصص');
            },
            child: const Text('إضافة تخصص')),
        const Divider(),
        Text(store.tr('إضافة مهمة (تظهر في لوحة العمل)', 'Add task'),
            style: Theme.of(context).textTheme.titleMedium),
        TextField(
            controller: taskTitle,
            decoration: const InputDecoration(labelText: 'عنوان المهمة')),
        TextField(
            controller: taskDesc,
            decoration: const InputDecoration(labelText: 'وصفها')),
        FilledButton(
            onPressed: () async {
              if (taskTitle.text.trim().isEmpty) return;
              (store.s['customTasks'] as List).add({
                'title': taskTitle.text.trim(),
                'desc': taskDesc.text.trim(),
              });
              taskTitle.clear();
              taskDesc.clear();
              await store.save();
              setState(() {});
              if (mounted) snack(context, 'أُضيفت المهمة');
            },
            child: const Text('إضافة مهمة')),
      ]),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final importC = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final p = store.profile!;
    return Scaffold(
      appBar: AppBar(title: Text(store.tr('الإعدادات', 'Settings'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SwitchListTile(
          value: store.dark,
          onChanged: (v) async {
            (store.s['settings'] as Map)['dark'] = v;
            await store.save();
            setState(() {});
          },
          title: Text(store.tr('الوضع الداكن', 'Dark mode')),
        ),
        ListTile(
          leading: const Icon(Icons.language),
          title: Text(store.tr('اللغة', 'Language')),
          subtitle: Text(store.isAr ? 'العربية RTL' : 'English LTR'),
          trailing: FilledButton(
              onPressed: () async {
                (store.s['settings'] as Map)['lang'] =
                    store.isAr ? 'en' : 'ar';
                await store.save();
                setState(() {});
              },
              child: Text(store.isAr ? 'English' : 'العربية')),
        ),
        const Divider(),
        FilledButton.icon(
          icon: const Icon(Icons.upload),
          label: Text(store.tr('تصدير تقدمي JSON (نسخ)', 'Export progress JSON')),
          onPressed: () async {
            await Clipboard.setData(
                ClipboardData(text: prettyJson(p)));
            if (context.mounted) {
              snack(context, store.tr('نُسخ JSON إلى الحافظة', 'Copied'));
            }
          },
        ),
        const SizedBox(height: 8),
        TextField(
            controller: importC,
            maxLines: 4,
            decoration: InputDecoration(
                border: const OutlineInputBorder(),
                hintText: store.tr('الصق JSON تقدم مستورد هنا...',
                    'Paste exported JSON...'))),
        OutlinedButton.icon(
          icon: const Icon(Icons.download),
          label: Text(store.tr('استيراد تقدم', 'Import progress')),
          onPressed: () async {
            try {
              final data = jsonDecode(importC.text) as Map<String, dynamic>;
              data['id'] = p['id'];
              final idx = store.profiles
                  .indexWhere((x) => (x as Map)['id'] == p['id']);
              store.profiles[idx] = data;
              await store.save();
              if (context.mounted) {
                snack(context, store.tr('استُورد التقدم', 'Imported'));
              }
            } catch (_) {
              if (context.mounted) {
                snack(context, store.tr('JSON غير صالح', 'Invalid JSON'));
              }
            }
          },
        ),
        const Divider(),
        OutlinedButton.icon(
          icon: const Icon(Icons.restart_alt, color: Colors.red),
          label: Text(store.tr('إعادة تعيين تقدمي', 'Reset my progress'),
              style: const TextStyle(color: Colors.red)),
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(store.tr('تأكيد؟', 'Confirm?')),
                content: Text(store.tr(
                    'سيُحذف تقدم هذا الملف وتذاكره ودرجاته.',
                    'This profile progress will be deleted.')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text(store.tr('إلغاء', 'Cancel'))),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(store.tr('حذف', 'Delete'))),
                ],
              ),
            );
            if (ok == true) {
              final fresh = newProfile(p['name'] as String, '', false);
              fresh['id'] = p['id'];
              fresh['role'] = p['role'];
              fresh['plan'] = p['plan'];
              fresh['pinHash'] = p['pinHash'];
              final idx = store.profiles
                  .indexWhere((x) => (x as Map)['id'] == p['id']);
              store.profiles[idx] = fresh;
              await store.save();
            }
          },
        ),
        const SizedBox(height: 16),
        card(
            context,
            Text(store.tr(
                'حدود صريحة: هذه النسخة دون إنترنت وبياناتها على جهازك فقط ومنفصلة عن نسخة الويب. المدير AI مرشد محلي بقواعد ذكية لا ذكاء سحابي. تحديات الكود فحص آلي لا تنفيذ. الخطط اختيار داخل التطبيق بلا دفع حقيقي.',
                'Honest limits: offline, on-device data separate from web; local rule-based mentor; code auto-check not execution; plans are in-app only.'))),
      ]),
    );
  }
}
