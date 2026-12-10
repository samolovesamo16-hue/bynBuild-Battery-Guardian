import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const BatteryGuardianApp());

class BatteryGuardianApp extends StatelessWidget {
  const BatteryGuardianApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'الحارس الذكي للبطارية',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF16A085)),
        scaffoldBackgroundColor: const Color(0xFFF4F7F8),
        fontFamily: 'Roboto',
      ),
      home: const DashboardPage(),
    );
  }
}

class BatteryData {
  final int level;
  final int temperature;
  final int voltage;
  final bool charging;
  final String technology;
  const BatteryData({required this.level, required this.temperature,
    required this.voltage, required this.charging, required this.technology});

  factory BatteryData.fromMap(Map<dynamic, dynamic> m) => BatteryData(
    level: (m['level'] ?? 0) as int,
    temperature: (m['temperature'] ?? 0) as int,
    voltage: (m['voltage'] ?? 0) as int,
    charging: (m['charging'] ?? false) as bool,
    technology: (m['technology'] ?? 'غير معروف').toString(),
  );
}

class AppUsage {
  final String packageName;
  final String label;
  final int minutes;
  final int lastUsed;
  const AppUsage(this.packageName, this.label, this.minutes, this.lastUsed);

  factory AppUsage.fromMap(Map<dynamic, dynamic> m) => AppUsage(
    '${m['packageName']}', '${m['label']}', (m['minutes'] ?? 0) as int,
    (m['lastUsed'] ?? 0) as int,
  );
}

class NativeBridge {
  static const _channel = MethodChannel('battery_guardian/native');
  static Future<BatteryData> battery() async =>
      BatteryData.fromMap(await _channel.invokeMethod('getBatteryInfo'));
  static Future<List<AppUsage>> usage() async {
    final rows = await _channel.invokeMethod<List<dynamic>>('getUsageStats') ?? [];
    return rows.map((e) => AppUsage.fromMap(Map<dynamic, dynamic>.from(e))).toList();
  }
  static Future<void> openUsageSettings() => _channel.invokeMethod('openUsageSettings');
  static Future<void> openBatterySettings() => _channel.invokeMethod('openBatterySettings');
  static Future<void> openAppDetails(String packageName) =>
      _channel.invokeMethod('openAppDetails', {'packageName': packageName});
  static Future<void> openPowerSettings() => _channel.invokeMethod('openPowerSettings');
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  BatteryData? battery;
  List<AppUsage> apps = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    setState(() { loading = true; error = null; });
    try {
      final b = await NativeBridge.battery();
      final a = await NativeBridge.usage();
      if (!mounted) return;
      setState(() { battery = b; apps = a; loading = false; });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() { error = e.message ?? 'تعذر قراءة بيانات الجهاز'; loading = false; });
    } catch (_) {
      if (!mounted) return;
      setState(() { error = 'حدث خطأ أثناء قراءة بيانات الجهاز'; loading = false; });
    }
  }

  String get tempText {
    final t = battery?.temperature ?? 0;
    return t > 0 ? '${(t / 10).toStringAsFixed(1)}°C' : 'غير متاح';
  }

  @override
  Widget build(BuildContext context) {
    final b = battery;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الحارس الذكي للبطارية', style: TextStyle(fontWeight: FontWeight.bold)),
          centerTitle: true,
          actions: [IconButton(onPressed: refresh, icon: const Icon(Icons.refresh))],
        ),
        body: RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF087F70), Color(0xFF20B99A)]),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(children: [
                  const Text('مستوى شحن البطارية', style: TextStyle(color: Colors.white, fontSize: 17)),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: 142, height: 142,
                    child: Stack(alignment: Alignment.center, children: [
                      SizedBox.expand(child: CircularProgressIndicator(
                        value: b == null ? null : b.level / 100,
                        strokeWidth: 11, backgroundColor: Colors.white24,
                        valueColor: const AlwaysStoppedAnimation(Colors.white),
                      )),
                      Text(b == null ? '--' : '${b.level}%',
                        style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.bold)),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  Text(b == null ? 'جارٍ قراءة حالة البطارية...' :
                    (b.charging ? 'الهاتف متصل بالشاحن' : 'الهاتف يعمل على البطارية'),
                    style: const TextStyle(color: Colors.white, fontSize: 15)),
                ]),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: _InfoCard(icon: Icons.thermostat, title: 'حرارة البطارية', value: tempText)),
                const SizedBox(width: 12),
                Expanded(child: _InfoCard(icon: Icons.bolt, title: 'الجهد الكهربائي',
                  value: b == null || b.voltage == 0 ? 'غير متاح' : '${(b.voltage / 1000).toStringAsFixed(2)} V')),
              ]),
              const SizedBox(height: 18),
              const Text('أدوات توفير الطاقة', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              _ActionTile(icon: Icons.battery_saver, title: 'إعدادات توفير البطارية',
                subtitle: 'فتح وضع توفير الطاقة الرسمي في أندرويد',
                onTap: () => NativeBridge.openBatterySettings()),
              _ActionTile(icon: Icons.tune, title: 'إدارة التطبيقات في الخلفية',
                subtitle: 'عرض استخدام التطبيقات وفتح إعداداتها لتقييد نشاطها',
                onTap: () => NativeBridge.openUsageSettings()),
              _ActionTile(icon: Icons.settings_power, title: 'إعدادات الطاقة',
                subtitle: 'إعدادات النظام المتعلقة بالطاقة',
                onTap: () => NativeBridge.openPowerSettings()),
              const SizedBox(height: 18),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('استهلاك التطبيقات', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                TextButton(onPressed: () async {
                  await NativeBridge.openUsageSettings();
                  await Future.delayed(const Duration(seconds: 2));
                  refresh();
                }, child: const Text('منح الصلاحية')),
              ]),
              const Text('تعرض القائمة وقت استخدام التطبيقات خلال آخر 24 ساعة. اضغط على تطبيق لفتح صفحة معلوماته وإدارة نشاطه.',
                style: TextStyle(color: Colors.black54, height: 1.5)),
              const SizedBox(height: 8),
              if (loading) const Center(child: Padding(
                padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
              if (error != null) _Notice(text: error!),
              if (!loading && error == null && apps.isEmpty)
                const _Notice(text: 'لا توجد بيانات بعد. امنح التطبيق صلاحية الوصول إلى بيانات الاستخدام ثم اضغط تحديث.'),
              ...apps.map((a) => Card(
                elevation: 0,
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.apps)),
                  title: Text(a.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('وقت الاستخدام: ${a.minutes} دقيقة'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => NativeBridge.openAppDetails(a.packageName),
                ),
              )),
              const SizedBox(height: 20),
              const Text('ملاحظة: أندرويد لا يسمح للتطبيقات العادية بإغلاق عمليات التطبيقات الأخرى بالقوة. يتيح هذا التطبيق مراقبة الاستخدام وفتح إعدادات النظام لتقييد التطبيقات يدويًا.',
                style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.6)),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final IconData icon; final String title; final String value;
  const _InfoCard({required this.icon, required this.title, required this.value});
  @override
  Widget build(BuildContext context) => Card(
    elevation: 0, child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
      Icon(icon, color: const Color(0xFF0B8F7B), size: 28),
      const SizedBox(height: 8), Text(title, style: const TextStyle(color: Colors.black54)),
      const SizedBox(height: 5), Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
    ])));
}

class _ActionTile extends StatelessWidget {
  final IconData icon; final String title; final String subtitle; final VoidCallback onTap;
  const _ActionTile({required this.icon, required this.title, required this.subtitle, required this.onTap});
  @override
  Widget build(BuildContext context) => Card(
    elevation: 0, child: ListTile(
      leading: CircleAvatar(backgroundColor: const Color(0xFFE0F3EF),
        child: Icon(icon, color: const Color(0xFF087F70))),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(subtitle), trailing: const Icon(Icons.chevron_left), onTap: onTap,
    ));
}

class _Notice extends StatelessWidget {
  final String text;
  const _Notice({required this.text});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(14)),
    child: Text(text, style: const TextStyle(height: 1.5)));
}
