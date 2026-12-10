import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
void main()=>runApp(const BatteryGuardianApp());
class BatteryGuardianApp extends StatelessWidget{
 const BatteryGuardianApp({super.key});
 @override Widget build(BuildContext context)=>MaterialApp(debugShowCheckedModeBanner:false,title:'الحارس الذكي للبطارية',
 theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF16A085)),scaffoldBackgroundColor:const Color(0xFFF4F7F8)),home:const DashboardPage());
}
class Bridge{
 static const c=MethodChannel('battery_guardian/native');
 static Future<Map> battery()async=>Map.from(await c.invokeMethod('getBatteryInfo'));
 static Future<List<Map>> apps()async=>(await c.invokeMethod<List>('getLaunchableApps')??[]).map((e)=>Map.from(e)).toList();
 static Future<List<Map>> usage()async=>(await c.invokeMethod<List>('getUsageStats')??[]).map((e)=>Map.from(e)).toList();
 static Future<Set<String>> selected()async=>Set<String>.from(await c.invokeMethod<List>('getSelectedApps')??[]);
 static Future<void> save(Set<String>s)=>c.invokeMethod('saveSelectedApps',{'packages':s.toList()});
 static Future<void> open(String m,[String?p])=>c.invokeMethod(m,p==null?null:{'packageName':p});
}
class DashboardPage extends StatefulWidget{const DashboardPage({super.key});@override State<DashboardPage>createState()=>_DashboardPageState();}
class _DashboardPageState extends State<DashboardPage>{
 Map battery={};List<Map>apps=[],usage=[];Set<String>selected={};bool busy=true;String query='';
 @override void initState(){super.initState();refresh();}
 Future<void>refresh()async{setState(()=>busy=true);try{final v=await Future.wait([Bridge.battery(),Bridge.apps(),Bridge.usage(),Bridge.selected()]);if(!mounted)return;setState(()=>{battery=v[0]as Map,apps=v[1]as List<Map>,usage=v[2]as List<Map>,selected=v[3]as Set<String>,busy=false});}catch(_){if(mounted)setState(()=>busy=false);}}
 Future<void>toggle(String p,bool on)async{setState(()=>on?selected.add(p):selected.remove(p));await Bridge.save(selected);}
 Future<void>restrictions()async{final chosen=apps.where((a)=>selected.contains(a['packageName'])).toList();if(chosen.isEmpty)return;await Bridge.open('openAppDetails',chosen.first['packageName']as String);if(!mounted)return;showDialog(context:context,builder:(c)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('تقييد نشاط التطبيقات'),content:Text('تم فتح إعدادات التطبيق '+chosen.first['label'].toString()+'. اختر البطارية ثم قيّد نشاط الخلفية. كرر ذلك لكل تطبيق محدد.'),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('حسنًا'))])));}
 @override Widget build(BuildContext context){
 final level=(battery['level']as int?)??0,temp=(battery['temperature']as int?)??0,volt=(battery['voltage']as int?)??0;
 final shown=apps.where((a)=>(a['label'].toString()+' '+a['packageName'].toString()).toLowerCase().contains(query.toLowerCase())).toList();
 return Directionality(textDirection:TextDirection.rtl,child:Scaffold(appBar:AppBar(title:const Text('الحارس الذكي للبطارية'),centerTitle:true,actions:[IconButton(onPressed:refresh,icon:const Icon(Icons.refresh))]),
 body:RefreshIndicator(onRefresh:refresh,child:ListView(padding:const EdgeInsets.all(16),children:[
 Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF087F70),Color(0xFF20B99A)]),borderRadius:BorderRadius.circular(24)),child:Column(children:[
 const Text('مستوى شحن البطارية',style:TextStyle(color:Colors.white,fontSize:17)),const SizedBox(height:14),
 SizedBox(width:140,height:140,child:Stack(alignment:Alignment.center,children:[SizedBox.expand(child:CircularProgressIndicator(value:level/100,strokeWidth:11,backgroundColor:Colors.white24,valueColor:const AlwaysStoppedAnimation(Colors.white))),Text(level.toString()+'%',style:const TextStyle(color:Colors.white,fontSize:36,fontWeight:FontWeight.bold))])),
 const SizedBox(height:10),Text((battery['charging']??false)?'الهاتف متصل بالشاحن':'الهاتف يعمل على البطارية',style:const TextStyle(color:Colors.white))])),
 Row(children:[Expanded(child:metric(Icons.thermostat,'حرارة البطارية',temp>0?(temp/10).toStringAsFixed(1)+'°C':'غير متاح')),Expanded(child:metric(Icons.bolt,'الجهد',volt>0?(volt/1000).toStringAsFixed(2)+' V':'غير متاح'))]),
 const SizedBox(height:18),const Text('أدوات توفير الطاقة',style:TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
 action(Icons.battery_saver,'إعدادات توفير البطارية','فتح إعدادات توفير الطاقة',()=>Bridge.open('openBatterySettings')),
 action(Icons.insights,'صلاحية بيانات الاستخدام','مراقبة استخدام التطبيقات',()=>Bridge.open('openUsageSettings')),
 const SizedBox(height:18),Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[const Text('التطبيقات المطلوب تقييدها',style:TextStyle(fontSize:19,fontWeight:FontWeight.bold)),Text(selected.length.toString()+' محدد')]),
 const Text('حدد التطبيقات التي تريد تقليل نشاطها في الخلفية. تحفظ اختياراتك على الهاتف.'),
 TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'ابحث عن تطبيق'),onChanged:(v)=>setState(()=>query=v)),
 if(busy)const Center(child:CircularProgressIndicator()),
 ...shown.map((a)=>Card(elevation:0,child:CheckboxListTile(value:selected.contains(a['packageName']),onChanged:(v)=>toggle(a['packageName']as String,v??false),title:Text(a['label'].toString()),subtitle:Text(a['packageName'].toString()),secondary:const CircleAvatar(child:Icon(Icons.apps)),controlAffinity:ListTileControlAffinity.leading))),
 FilledButton.icon(onPressed:selected.isEmpty?null:restrictions,icon:const Icon(Icons.shield_moon),label:const Text('فتح إعدادات تقييد التطبيقات المحددة')),
 const SizedBox(height:18),const Text('استخدام التطبيقات خلال آخر 24 ساعة',style:TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
 ...usage.take(15).map((u)=>Card(elevation:0,child:ListTile(title:Text(u['label'].toString()),subtitle:Text('وقت الاستخدام: '+u['minutes'].toString()+' دقيقة'),trailing:IconButton(icon:const Icon(Icons.settings),onPressed:()=>Bridge.open('openAppDetails',u['packageName']as String))))),
 const Text('تنبيه: أندرويد لا يسمح للتطبيقات العادية بإيقاف التطبيقات الأخرى بالقوة أو ضمان منعها من إعادة التشغيل. التقييد الفعلي يتم من إعدادات النظام ويختلف حسب الشركة وإصدار أندرويد.',style:TextStyle(fontSize:12,color:Colors.black54,height:1.6))
 ]))));
 }
 Widget metric(IconData i,String t,String v)=>Card(elevation:0,child:Padding(padding:const EdgeInsets.all(12),child:Column(children:[Icon(i),Text(t),Text(v,style:const TextStyle(fontWeight:FontWeight.bold))])));
 Widget action(IconData i,String t,String s,VoidCallback f)=>Card(elevation:0,child:ListTile(leading:Icon(i),title:Text(t),subtitle:Text(s),onTap:f));
}