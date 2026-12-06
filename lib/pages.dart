import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'api.dart';

typedef M = Map<String, dynamic>;

const plum = Color(0xFF6B2352);
const rose = Color(0xFFB5446E);
const gold = Color(0xFFD4A24C);
const ivory = Color(0xFFFBF6F1);
const blush = Color(0xFFF7E3E6);
const mut = Color(0xFF8F8190);

TextStyle serif(double s, {Color c = plum}) => TextStyle(fontFamily: 'serif', fontSize: s, fontWeight: FontWeight.w700, color: c);
String aed(num n) => 'AED ${n.round()}';
const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String fday(DateTime d) => '${_wd[d.weekday - 1]} ${d.day} ${_mo[d.month - 1]}';
String ftime(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String imgFor(M s) {
  final n = '${s['name']}'.toLowerCase();
  const k = {
    'blow': 'blowdry', 'haircut': 'haircut', 'color': 'color', 'keratin': 'keratin',
    'charcoal': 'charcoal', 'cleansing': 'facial', 'party': 'party', 'glam': 'glam',
    'manicure': 'manicure', 'bridal': 'bridal', 'spa': 'spamask', 'pedicure': 'pedicure'
  };
  for (final e in k.entries) {
    if (n.contains(e.key)) return 'assets/images/${e.value}.jpg';
  }
  const c = {'Hair': 'haircut', 'Skin': 'facial', 'Makeup': 'party', 'Nails': 'manicure', 'Bridal': 'bridal', 'Spa': 'spamask'};
  return 'assets/images/${c[s['category']] ?? 'haircut'}.jpg';
}

void toast(BuildContext c, String m) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));
}

Future<bool> confirmDlg(BuildContext c, String text, String yes) async {
  final r = await showDialog<bool>(
    context: c,
    builder: (_) => AlertDialog(
      content: Text(text),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
        FilledButton(onPressed: () => Navigator.pop(c, true), style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD64550)), child: Text(yes)),
      ],
    ),
  );
  return r == true;
}

// ---------------- DATA STORE ----------------
class Store extends ChangeNotifier {
  List<M> services = [], plans = [], staff = [], bookings = [], coinLog = [];
  bool coinsOn = false;
  int coins = 0, goal = 500, rewardAed = 100;
  String level = 'Silver';
  double voucher = 0;
  M? plan;
  String? memEnd;
  bool loading = false;

  bool get active => plan != null && memEnd != null && memEnd!.compareTo(iso(DateTime.now())) >= 0;
  int get disc => active ? (plan!['discountPct'] as num).toInt() : 0;
  List<M> _l(dynamic d) => d is List ? d.map((e) => Map<String, dynamic>.from(e as Map)).toList() : <M>[];
  M svcOf(int id) => services.firstWhere((s) => (s['id'] as num).toInt() == id, orElse: () => <String, dynamic>{'id': id, 'name': 'Service', 'category': '', 'price': 0, 'durationMin': 60});

  void clear() {
    services = [];
    plans = [];
    staff = [];
    bookings = [];
    coinLog = [];
    coinsOn = false;
    coins = 0;
    plan = null;
    memEnd = null;
    notifyListeners();
  }

  Future<void> refresh() async {
    loading = true;
    notifyListeners();
    final r = await Future.wait([
      Api.get('/api/services'),
      Api.get('/api/plans'),
      Api.get('/api/staff'),
      Api.get('/api/bookings/mine'),
      Api.get('/api/memberships/mine'),
      Api.get('/api/coins/me'),
    ]);
    if (r[0].ok) services = _l(r[0].data);
    if (r[1].ok) plans = _l(r[1].data);
    if (r[2].ok) staff = _l(r[2].data);
    if (r[3].ok) bookings = _l(r[3].data);
    final cr = r[5];
    if (cr.ok && cr.data is Map) {
      final d = cr.data as Map;
      coinsOn = true;
      coins = (d['balance'] as num?)?.toInt() ?? 0;
      goal = (d['goal'] as num?)?.toInt() ?? 500;
      rewardAed = (d['rewardAed'] as num?)?.toInt() ?? 100;
      level = '${d['level'] ?? 'Silver'}';
      voucher = (d['voucherAed'] as num?)?.toDouble() ?? 0;
      coinLog = _l(d['history']);
    } else {
      coinsOn = false;
    }
    final m = r[4].data;
    if (r[4].ok && m is Map && m['membership'] != null && m['plan'] != null) {
      plan = Map<String, dynamic>.from(m['plan'] as Map);
      memEnd = m['membership']['endDate'].toString().substring(0, 10);
    } else {
      plan = null;
      memEnd = null;
    }
    loading = false;
    notifyListeners();
  }
}

final store = Store();

// ---------------- LOGIN ----------------
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginState();
}

class _LoginState extends State<LoginPage> {
  final e = TextEditingController(), p = TextEditingController(), n = TextEditingController();
  bool busy = false, hide = true;
  String? err;

  Future<void> go(bool reg) async {
    if (e.text.trim().isEmpty || p.text.isEmpty) {
      setState(() => err = 'Enter your email and password');
      return;
    }
    if (reg && n.text.trim().isEmpty) {
      setState(() => err = 'Enter your name to create an account');
      return;
    }
    setState(() {
      busy = true;
      err = null;
    });
    final r = await Api.post(reg ? '/api/auth/register' : '/api/auth/login',
        reg ? {'name': n.text.trim(), 'email': e.text.trim(), 'password': p.text} : {'email': e.text.trim(), 'password': p.text});
    if (!mounted) return;
    if (r.ok) {
      store.clear();
      await Api.save(r.data['token'] as String, r.data['role'] as String, r.data['name'] as String);
    } else {
      setState(() {
        busy = false;
        err = r.error;
      });
    }
  }

  InputDecoration _d(String h) => InputDecoration(hintText: h, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(fit: StackFit.expand, children: [
        Image.asset('assets/images/hero.jpg', fit: BoxFit.cover),
        Container(color: plum.withOpacity(0.84)),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Glow Beauty', style: serif(40, c: Colors.white)),
                const SizedBox(height: 6),
                const Text('Salon memberships & booking · Dubai', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 26),
                TextField(controller: e, keyboardType: TextInputType.emailAddress, decoration: _d('Email')),
                const SizedBox(height: 10),
                TextField(
                  controller: p,
                  obscureText: hide,
                  decoration: _d('Password').copyWith(
                    suffixIcon: IconButton(
                      tooltip: hide ? 'Show password' : 'Hide password',
                      icon: Icon(hide ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: mut),
                      onPressed: () => setState(() => hide = !hide),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(controller: n, decoration: _d('Your name (only for a new account)')),
                if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: const TextStyle(color: Color(0xFFFFC9C9)), textAlign: TextAlign.center)),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: busy ? null : () => go(false),
                    style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: const Color(0xFF3B2A10), padding: const EdgeInsets.all(16)),
                    child: busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Login', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: busy ? null : () => go(true),
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white70), padding: const EdgeInsets.all(16)),
                    child: const Text('Create new account'),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class OwnerNote extends StatelessWidget {
  const OwnerNote({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Owner account', style: serif(28)),
            const SizedBox(height: 12),
            const Text('The owner panel opens in a web browser on a laptop:\nglowsalon2026.runasp.net', textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton(onPressed: () => Api.save(null, '', ''), child: const Text('Log out')),
          ]),
        ),
      ),
    );
  }
}

// ---------------- SHELL ----------------
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int i = 0;
  @override
  void initState() {
    super.initState();
    store.refresh();
  }

  void goTab(int v) => setState(() => i = v);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        top: i != 0,
        child: AnimatedBuilder(
          animation: store,
          builder: (_, __) {
            if (store.loading && store.services.isEmpty) return const Center(child: CircularProgressIndicator());
            return [homeTab(context, goTab), const ServicesTab(), plansTab(context), bookingsTab(context), rewardsTab(context)][i];
          },
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: i,
        onDestinationSelected: goTab,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.content_cut), label: 'Services'),
          NavigationDestination(icon: Icon(Icons.workspace_premium_outlined), label: 'Plans'),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), label: 'Bookings'),
          NavigationDestination(icon: Icon(Icons.stars_outlined), label: 'Rewards'),
        ],
      ),
    );
  }
}

Widget svcCard(BuildContext c, M s) {
  return Container(
    margin: const EdgeInsets.only(bottom: 16),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x1F6B2352), blurRadius: 18, offset: Offset(0, 6))]),
    clipBehavior: Clip.antiAlias,
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Stack(children: [
        Image.asset(imgFor(s), height: 165, width: double.infinity, fit: BoxFit.cover),
        Positioned(
          top: 12, right: 12,
          child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)), child: Text(aed(s['price'] as num), style: const TextStyle(color: plum, fontWeight: FontWeight.w800))),
        ),
        Positioned(
          top: 12, left: 12,
          child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: plum.withOpacity(0.85), borderRadius: BorderRadius.circular(14)), child: Text('${s['category']}', style: const TextStyle(color: Colors.white, fontSize: 12))),
        ),
      ]),
      Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 2),
              Text('${s['durationMin']} min', style: const TextStyle(color: mut, fontSize: 13)),
            ]),
          ),
          FilledButton(onPressed: () => openBooking(c, s), style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12)), child: const Text('Book')),
        ]),
      ),
    ]),
  );
}

// ---------------- HOME ----------------
Widget homeTab(BuildContext c, void Function(int) goTab) {
  Widget mem;
  if (store.active) {
    final left = DateTime.parse(store.memEnd!).difference(DateTime.parse(iso(DateTime.now()))).inDays;
    final days = (store.plan!['days'] as num).toInt();
    mem = Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const LinearGradient(colors: [Color(0xFF4B1D3F), Color(0xFF9B3F73), gold])),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('👑 ${store.plan!['name']} Member', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3), decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)), child: Text('${store.disc}% OFF', style: const TextStyle(color: Colors.white))),
        ]),
        const SizedBox(height: 12),
        LinearProgressIndicator(value: (left / days).clamp(0.05, 1.0).toDouble(), color: gold, backgroundColor: Colors.white24, minHeight: 7, borderRadius: BorderRadius.circular(8)),
        const SizedBox(height: 6),
        Text('$left days left · expires ${fday(DateTime.parse(store.memEnd!))}', style: const TextStyle(color: Colors.white)),
      ]),
    );
  } else {
    mem = Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const LinearGradient(colors: [plum, Color(0xFFD4789E)])),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Become a member', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 17)),
        const SizedBox(height: 4),
        const Text('Save up to 30% on every visit.', style: TextStyle(color: Colors.white)),
        const SizedBox(height: 10),
        FilledButton(onPressed: () => goTab(2), style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: const Color(0xFF3B2A10)), child: const Text('See plans')),
      ]),
    );
  }
  final pop = store.services.take(4).toList();
  return RefreshIndicator(
    onRefresh: store.refresh,
    child: ListView(padding: EdgeInsets.zero, children: [
      Stack(children: [
        Image.asset('assets/images/hero.jpg', height: 260, width: double.infinity, fit: BoxFit.cover, alignment: Alignment.topCenter),
        Container(height: 260, decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xE64B1D3F)]))),
        Positioned(
          left: 20, right: 20, bottom: 20,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Hello, ${Api.name} ✨', style: const TextStyle(color: Colors.white70)),
            Text('Look & feel your best', style: serif(28, c: Colors.white)),
            const SizedBox(height: 10),
            FilledButton(onPressed: () => goTab(1), style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: const Color(0xFF3B2A10)), child: const Text('Book a service')),
          ]),
        ),
        Positioned(
          right: 6, top: 30,
          child: IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout, color: Colors.white),
            onPressed: () async {
              if (await confirmDlg(c, 'Log out of Glow Beauty?', 'Log out')) await Api.save(null, '', '');
            },
          ),
        ),
      ]),
      mem,
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text('Popular services', style: serif(20))),
      SizedBox(
        height: 190,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(16),
          children: pop
              .map((s) => GestureDetector(
                    onTap: () => openBooking(c, s),
                    child: Container(
                      width: 150,
                      margin: const EdgeInsets.only(right: 12),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFEFE2E0))),
                      clipBehavior: Clip.antiAlias,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Image.asset(imgFor(s), height: 95, width: 150, fit: BoxFit.cover),
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${s['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(aed(s['price'] as num), style: const TextStyle(color: mut)),
                          ]),
                        ),
                      ]),
                    ),
                  ))
              .toList(),
        ),
      ),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text('Gallery', style: serif(20))),
      Padding(
        padding: const EdgeInsets.all(16),
        child: GridView.count(
          crossAxisCount: 2, mainAxisSpacing: 8, crossAxisSpacing: 8, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          children: ['gal1', 'gal2', 'gal3', 'gal4'].map((k) => ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.asset('assets/images/$k.jpg', fit: BoxFit.cover))).toList(),
        ),
      ),
    ]),
  );
}

// ---------------- SERVICES ----------------
class ServicesTab extends StatefulWidget {
  const ServicesTab({super.key});
  @override
  State<ServicesTab> createState() => _ServicesState();
}

class _ServicesState extends State<ServicesTab> {
  String cat = 'All', q = '';
  @override
  Widget build(BuildContext context) {
    final list = store.services.where((s) => (cat == 'All' || s['category'] == cat) && '${s['name']}'.toLowerCase().contains(q.toLowerCase())).toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Services', style: serif(26)),
          const SizedBox(height: 10),
          TextField(
            onChanged: (v) => setState(() => q = v),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Search services', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)),
          ),
        ]),
      ),
      SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: ['All', 'Hair', 'Skin', 'Makeup', 'Nails', 'Bridal', 'Spa']
              .map((x) => Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6), child: ChoiceChip(label: Text(x), selected: cat == x, onSelected: (_) => setState(() => cat = x))))
              .toList(),
        ),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: store.refresh,
          child: ListView(padding: const EdgeInsets.all(16), children: list.isEmpty ? [const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('No services found', style: TextStyle(color: mut))))] : list.map((s) => svcCard(context, s)).toList()),
        ),
      ),
    ]);
  }
}

// ---------------- PLANS ----------------
Widget plansTab(BuildContext c) {
  return RefreshIndicator(
    onRefresh: store.refresh,
    child: ListView(padding: const EdgeInsets.all(16), children: [
      Text('Membership plans', style: serif(26)),
      const SizedBox(height: 10),
      if (store.active)
        Card(
          color: Colors.white, elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Expanded(child: Text('Active: ${store.plan!['name']} until ${fday(DateTime.parse(store.memEnd!))}')),
              TextButton(
                onPressed: () async {
                  if (await confirmDlg(c, 'Cancel your membership?', 'Yes, cancel')) {
                    await Api.post('/api/memberships/cancel');
                    await store.refresh();
                    if (c.mounted) toast(c, 'Membership cancelled');
                  }
                },
                child: const Text('Cancel', style: TextStyle(color: Color(0xFFD64550))),
              ),
            ]),
          ),
        ),
      ...store.plans.map((p) {
        final popular = p['name'] == 'Quarterly';
        return Card(
          color: Colors.white, elevation: 0, margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: popular ? gold : const Color(0xFFEFE2E0), width: popular ? 2 : 1)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('${p['name']}', style: serif(22)),
                if (popular) Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3), decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(10)), child: const Text('Most popular', style: TextStyle(color: Colors.white, fontSize: 12))),
              ]),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(aed(p['price'] as num), style: const TextStyle(color: plum, fontWeight: FontWeight.w800, fontSize: 24)),
                Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3), decoration: BoxDecoration(color: const Color(0xFFDFF3E7), borderRadius: BorderRadius.circular(10)), child: Text('Save ${p['discountPct']}%', style: const TextStyle(color: Color(0xFF2F9E6B), fontWeight: FontWeight.w600))),
              ]),
              const SizedBox(height: 6),
              Text('${p['days']} days · ${p['benefits']}', style: const TextStyle(color: mut)),
              const SizedBox(height: 12),
              SizedBox(width: double.infinity, child: FilledButton(onPressed: () => payDialog(c, p), child: Text(store.active ? 'Switch / Renew' : 'Join now'))),
            ]),
          ),
        );
      }),
    ]),
  );
}

Future<void> payDialog(BuildContext c, M p) async {
  final price = (p['price'] as num).toDouble();
  const methods = [
    ['Card (Visa / Mastercard)', 'Stripe', Icons.credit_card],
    ['Apple Pay / Google Pay', 'Stripe Wallet', Icons.phone_iphone],
    ['Ziina', 'Ziina', Icons.bolt],
    ['Telr', 'Telr', Icons.lock_outline],
    ['Tabby - pay in 4', 'Tabby', Icons.splitscreen_outlined],
    ['Tamara - split payments', 'Tamara', Icons.pie_chart_outline],
    ['PayPal', 'PayPal', Icons.account_balance_wallet_outlined],
  ];
  final method = await showModalBottomSheet<String>(
    context: c,
    backgroundColor: ivory,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (_) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Pay for ${p['name']}', style: serif(22)),
          const SizedBox(height: 4),
          Text('${aed(price)} + 5% VAT = ${aed(price * 1.05)}', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          ...methods.map((m) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFEFE2E0))),
                child: ListTile(
                  leading: Icon(m[2] as IconData, color: plum),
                  title: Text(m[0] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(c, m[1] as String),
                ),
              )),
          const SizedBox(height: 6),
          const Text('Demo mode: no real charge. Live gateways are connected after the salon account is approved.', style: TextStyle(color: mut, fontSize: 12)),
        ]),
      ),
    ),
  );
  if (method == null) return;
  final r = await Api.post('/api/memberships/buy', {'planId': p['id'], 'method': method});
  if (!c.mounted) return;
  if (r.ok) {
    await store.refresh();
    if (c.mounted) toast(c, '🎉 ${p['name']} membership is active!');
  } else {
    toast(c, r.error);
  }
}

// ---------------- BOOKINGS ----------------
Widget bookingsTab(BuildContext c) {
  final all = [...store.bookings]..sort((a, b) => '${a['start']}'.compareTo('${b['start']}'));
  final up = all.where((b) => b['status'] == 'confirmed').toList();
  final past = all.where((b) => b['status'] != 'confirmed').toList().reversed.toList();
  Widget row(M b, bool u) {
    final s = store.svcOf((b['serviceId'] as num).toInt());
    final d = DateTime.parse('${b['start']}');
    final st = '${b['status']}';
    final who = store.staff.where((x) => x['id'] == b['staffId']).map((x) => '${x['name']}').join();
    return Card(
      color: Colors.white, elevation: 0, margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFFEFE2E0))),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Expanded(child: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3), decoration: BoxDecoration(color: st == 'cancelled' ? const Color(0xFFF9DDDB) : st == 'completed' ? const Color(0xFFDFF3E7) : blush, borderRadius: BorderRadius.circular(10)), child: Text(st, style: const TextStyle(fontSize: 12))),
          ]),
          Text('${fday(d)} · ${ftime(d)}${who.isEmpty ? '' : ' · with $who'}', style: const TextStyle(color: mut)),
          if (u)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                OutlinedButton(onPressed: () => openBooking(c, s, old: (b['id'] as num).toInt()), child: const Text('Reschedule')),
                const SizedBox(width: 10),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD64550)),
                  onPressed: () async {
                    if (!await confirmDlg(c, 'Cancel this booking? It is free up to 2 hours before your visit.', 'Yes, cancel')) return;
                    final r = await Api.post('/api/bookings/${b['id']}/cancel');
                    await store.refresh();
                    if (c.mounted) toast(c, r.ok ? 'Booking cancelled' : r.error);
                  },
                  child: const Text('Cancel'),
                ),
              ]),
            ),
        ]),
      ),
    );
  }

  return RefreshIndicator(
    onRefresh: store.refresh,
    child: ListView(padding: const EdgeInsets.all(16), children: [
      Text('My bookings', style: serif(26)),
      Text('Upcoming', style: serif(18)),
      const SizedBox(height: 8),
      if (up.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No upcoming bookings yet 🌸', style: TextStyle(color: mut))),
      ...up.map((b) => row(b, true)),
      Text('Past', style: serif(18)),
      const SizedBox(height: 8),
      if (past.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Nothing yet', style: TextStyle(color: mut))),
      ...past.map((b) => row(b, false)),
    ]),
  );
}

// ---------------- REWARDS ----------------
Widget rewardsTab(BuildContext c) {
  final prog = (store.coins / store.goal).clamp(0.0, 1.0).toDouble();
  final can = store.coins >= store.goal;
  return RefreshIndicator(
    onRefresh: store.refresh,
    child: ListView(padding: const EdgeInsets.all(16), children: [
      Text('Rewards', style: serif(26)),
      const SizedBox(height: 12),
      if (store.coinsOn)
        Container(
          padding: const EdgeInsets.all(18),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), gradient: const LinearGradient(colors: [Color(0xFF4B1D3F), Color(0xFFB5446E)])),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Glow Coins', style: TextStyle(color: Colors.white70)),
              Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(12)), child: Text(store.level, style: const TextStyle(color: Color(0xFF3B2A10), fontWeight: FontWeight.w700))),
            ]),
            const SizedBox(height: 4),
            Row(children: [const Text('🪙 ', style: TextStyle(fontSize: 30)), Text('${store.coins}', style: serif(42, c: Colors.white))]),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: prog, color: gold, backgroundColor: Colors.white24, minHeight: 8, borderRadius: BorderRadius.circular(8)),
            const SizedBox(height: 8),
            Text(can ? 'You unlocked a free service reward!' : '${store.goal - store.coins} more coins to unlock AED ${store.rewardAed} off a service', style: const TextStyle(color: Colors.white)),
            if (store.voucher > 0) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Voucher ready: AED ${store.voucher.round()} off your next booking', style: const TextStyle(color: Color(0xFFE8C987), fontWeight: FontWeight.w700))),
            if (can)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: const Color(0xFF3B2A10)),
                  onPressed: () async {
                    final r = await Api.post('/api/coins/redeem');
                    await store.refresh();
                    if (c.mounted) toast(c, r.ok ? 'Reward unlocked! It will apply to your next booking.' : r.error);
                  },
                  child: const Text('Redeem reward'),
                ),
              ),
          ]),
        ),
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: const Color(0xFF3B2A10), padding: const EdgeInsets.all(16)),
          onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const ScanPage())),
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Scan to check in', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        ),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x1A6B2352), blurRadius: 16, offset: Offset(0, 5))]),
        child: Column(children: [
          const Text('My member QR', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          QrImageView(data: 'MEM-${Api.uid ?? 0}', size: 170),
          Text(Api.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          const SizedBox(height: 6),
          Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5), decoration: BoxDecoration(color: store.active ? const Color(0xFFDFF3E7) : const Color(0xFFF9DDDB), borderRadius: BorderRadius.circular(12)), child: Text(store.active ? '${store.plan!['name']} · valid until ${fday(DateTime.parse(store.memEnd!))}' : 'No active membership')),
        ]),
      ),
      if (store.coinsOn && store.coinLog.isNotEmpty) ...[
        const SizedBox(height: 18),
        Text('Coin history', style: serif(18)),
        const SizedBox(height: 8),
        ...store.coinLog.take(10).map((e) => ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${e['reason']}'),
              subtitle: Text('${e['date']}'.length >= 10 ? '${e['date']}'.substring(0, 10) : '${e['date']}', style: const TextStyle(color: mut)),
              trailing: Text('${(e['points'] as num) >= 0 ? '+' : ''}${e['points']}', style: TextStyle(fontWeight: FontWeight.w800, color: (e['points'] as num) >= 0 ? const Color(0xFF2F9E6B) : const Color(0xFFD64550))),
            )),
      ],
      const SizedBox(height: 14),
      OutlinedButton(
        onPressed: () async {
          if (await confirmDlg(c, 'Log out of Glow Beauty?', 'Log out')) await Api.save(null, '', '');
        },
        child: const Text('Log out'),
      ),
    ]),
  );
}

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanState();
}

class _ScanState extends State<ScanPage> {
  bool busy = false;

  Future<void> _on(BarcodeCapture cap) async {
    if (busy || cap.barcodes.isEmpty) return;
    final code = cap.barcodes.first.rawValue;
    if (code == null) return;
    busy = true;
    final r = await Api.post('/api/checkin', {'code': code});
    if (!mounted) return;
    await store.refresh();
    final msg = (r.ok && r.data is Map && r.data['message'] != null) ? '${r.data['message']}' : (r.ok ? 'You are checked in.' : r.error);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dc) => AlertDialog(
        title: Text(r.ok ? 'Welcome! ✨' : 'Check-in'),
        content: Text(msg),
        actions: [TextButton(onPressed: () => Navigator.pop(dc), child: const Text('OK'))],
      ),
    );
    if (!mounted) return;
    if (r.ok) {
      Navigator.pop(context);
    } else {
      busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan the salon QR')),
      body: Stack(children: [
        MobileScanner(onDetect: _on),
        Center(child: Container(width: 240, height: 240, decoration: BoxDecoration(border: Border.all(color: gold, width: 3), borderRadius: BorderRadius.circular(22)))),
        const Positioned(bottom: 40, left: 0, right: 0, child: Center(child: Text('Point the camera at the QR code at reception', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)))),
      ]),
    );
  }
}

// ---------------- BOOKING SHEET ----------------
Future<void> openBooking(BuildContext c, M s, {int? old}) {
  return showModalBottomSheet<void>(
    context: c,
    isScrollControlled: true,
    backgroundColor: ivory,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (_) => BookingSheet(service: s, old: old),
  );
}

class BookingSheet extends StatefulWidget {
  final M service;
  final int? old;
  const BookingSheet({super.key, required this.service, this.old});
  @override
  State<BookingSheet> createState() => _BookingState();
}

class _BookingState extends State<BookingSheet> {
  DateTime day = DateTime.now();
  int staff = 0;
  String? start;
  List<dynamic> slots = [];
  bool loadingSlots = true, busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loadingSlots = true;
      start = null;
    });
    final r = await Api.get('/api/slots?serviceId=${widget.service['id']}&date=${iso(day)}${staff > 0 ? '&staffId=$staff' : ''}');
    if (!mounted) return;
    setState(() {
      slots = (r.ok && r.data is List) ? r.data as List<dynamic> : [];
      loadingSlots = false;
    });
  }

  Future<void> _confirm() async {
    setState(() => busy = true);
    final r = await Api.post('/api/bookings', {'serviceId': widget.service['id'], 'staffId': staff > 0 ? staff : null, 'start': start});
    if (!mounted) return;
    if (!r.ok) {
      setState(() => busy = false);
      toast(context, r.error);
      _load();
      return;
    }
    if (widget.old != null) await Api.post('/api/bookings/${widget.old}/cancel');
    await store.refresh();
    if (!mounted) return;
    final m = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    m.showSnackBar(const SnackBar(content: Text('✅ Booking confirmed'), behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.service;
    final price = (s['price'] as num).toDouble();
    final d = (price * store.disc / 100).roundToDouble();
    final vat = (price - d) * 0.05;
    final days = List.generate(7, (i) => DateTime.now().add(Duration(days: i)));
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${widget.old != null ? 'Reschedule' : 'Book'}: ${s['name']}', style: serif(20))),
            IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
          ]),
          const Text('1. Pick a day', style: TextStyle(fontWeight: FontWeight.w700)),
          SizedBox(
            height: 50,
            child: ListView(scrollDirection: Axis.horizontal, children: days.map((x) => Padding(padding: const EdgeInsets.only(right: 8, top: 8), child: ChoiceChip(label: Text(fday(x)), selected: iso(x) == iso(day), onSelected: (_) {
                  day = x;
                  _load();
                }))).toList()),
          ),
          const SizedBox(height: 8),
          const Text('2. Beautician', style: TextStyle(fontWeight: FontWeight.w700)),
          SizedBox(
            height: 50,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              Padding(padding: const EdgeInsets.only(right: 8, top: 8), child: ChoiceChip(label: const Text('Any'), selected: staff == 0, onSelected: (_) {
                    staff = 0;
                    _load();
                  })),
              ...store.staff.map((x) => Padding(padding: const EdgeInsets.only(right: 8, top: 8), child: ChoiceChip(label: Text('${x['name']}'), selected: staff == (x['id'] as num).toInt(), onSelected: (_) {
                    staff = (x['id'] as num).toInt();
                    _load();
                  }))),
            ]),
          ),
          const SizedBox(height: 8),
          const Text('3. Time', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (loadingSlots)
            const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
          else if (slots.isEmpty)
            const Text('No slots available', style: TextStyle(color: mut))
          else
            Wrap(
              spacing: 8, runSpacing: 8,
              children: slots.map((x) {
                final ok = x['available'] == true;
                final st = '${x['start']}';
                return ChoiceChip(label: Text('${x['time']}'), selected: start == st, onSelected: ok ? (_) => setState(() => start = st) : null);
              }).toList(),
            ),
          const SizedBox(height: 14),
          Card(
            color: Colors.white, elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Price'), Text(aed(price))]),
                if (d > 0) Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Member discount', style: TextStyle(color: Color(0xFF2F9E6B))), Text('- ${aed(d)}', style: const TextStyle(color: Color(0xFF2F9E6B)))]) else const Align(alignment: Alignment.centerLeft, child: Text('Join a plan to save up to 30%', style: TextStyle(color: mut, fontSize: 12))),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('VAT 5%'), Text(aed(vat))]),
                const Divider(),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Total', style: TextStyle(fontWeight: FontWeight.w800)), Text(aed(price - d + vat), style: const TextStyle(fontWeight: FontWeight.w800))]),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: (start == null || busy) ? null : _confirm, style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)), child: busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Confirm booking'))),
        ]),
      ),
    );
  }
}


// ---------------- ONBOARDING ----------------
class Onboarding extends StatefulWidget {
  const Onboarding({super.key});
  @override
  State<Onboarding> createState() => _OnbState();
}

class _OnbState extends State<Onboarding> {
  final ctl = PageController();
  int i = 0;
  static const slides = [
    ['hero', 'Welcome to Glow', 'Book beauty services in a few taps, any time you like.'],
    ['facial', 'Join as a member', 'Weekly to yearly plans with up to 30% off on every visit.'],
    ['bridal', 'Earn Glow Coins', 'Collect coins on every visit and unlock free services.'],
  ];
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        PageView.builder(
          controller: ctl,
          itemCount: slides.length,
          onPageChanged: (v) => setState(() => i = v),
          itemBuilder: (_, k) => Stack(fit: StackFit.expand, children: [
            Image.asset('assets/images/${slides[k][0]}.jpg', fit: BoxFit.cover),
            Container(decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x33000000), Color(0xEE4B1D3F)]))),
            Positioned(
              left: 28, right: 28, bottom: 150,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(slides[k][1], style: serif(36, c: Colors.white)),
                const SizedBox(height: 10),
                Text(slides[k][2], style: const TextStyle(color: Colors.white70, fontSize: 16)),
              ]),
            ),
          ]),
        ),
        Positioned(
          left: 28, right: 28, bottom: 50,
          child: Row(children: [
            ...List.generate(slides.length, (k) => Container(margin: const EdgeInsets.only(right: 6), width: k == i ? 22 : 8, height: 8, decoration: BoxDecoration(color: k == i ? gold : Colors.white54, borderRadius: BorderRadius.circular(8)))),
            const Spacer(),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: const Color(0xFF3B2A10), padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14)),
              onPressed: () {
                if (i == slides.length - 1) {
                  Api.markSeen();
                } else {
                  ctl.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
                }
              },
              child: Text(i == slides.length - 1 ? 'Get started' : 'Next', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
        Positioned(top: 44, right: 12, child: TextButton(onPressed: Api.markSeen, child: const Text('Skip', style: TextStyle(color: Colors.white)))),
      ]),
    );
  }
}
