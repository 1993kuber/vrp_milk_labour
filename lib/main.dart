import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:another_telephony/telephony.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:intl/intl.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const VRPLabourApp());
}

class VRPLabourApp extends StatelessWidget {
  const VRPLabourApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'VRP Labour App',
      theme: ThemeData(primarySwatch: Colors.green, useMaterial3: true),
      home: const LabourHomeScreen(),
    );
  }
}

class LabourHomeScreen extends StatefulWidget {
  const LabourHomeScreen({super.key});

  @override
  State<LabourHomeScreen> createState() => _LabourHomeScreenState();
}

class _LabourHomeScreenState extends State<LabourHomeScreen> {
  final Telephony telephony = Telephony.instance;
  final List<String> labours = ['வெற்றி', 'கணேசமூர்த்தி', 'அஜித்', 'அழகு'];
  String? selectedLabour;
  String? activeCustomerId;
  Map<String, dynamic>? activeCustomerData;
  bool isExpanded = false;
  bool isSaving = false;

  String literInput = '';

  String get todayDate => DateFormat('yyyy-MM-dd').format(DateTime.now());
  String get session => DateTime.now().hour < 12 ? 'காலை' : 'மாலை';

  @override
  void initState() {
    super.initState();
    _requestPermission();
  }

  Future<void> _requestPermission() async {
    await Permission.sms.request();
  }

  double _parseRate(dynamic rawRate) {
    if (rawRate is num) return rawRate.toDouble();
    if (rawRate is String) return double.tryParse(rawRate) ?? 0.0;
    return 0.0;
  }

  double _currentLiters() {
    final normalized = literInput.startsWith('.') ? '0$literInput' : literInput;
    return double.tryParse(normalized) ?? 0.0;
  }

  void _onKeypadPress(String val) {
    setState(() {
      if (val == 'C') {
        literInput = '';
      } else if (val == 'DEL') {
        if (literInput.isNotEmpty) {
          literInput = literInput.substring(0, literInput.length - 1);
        }
      } else if (val == '.') {
        if (literInput.contains('.')) return;
        literInput = literInput.isEmpty ? '0.' : '$literInput.';
      } else {
        if (literInput == '0') literInput = '';
        literInput += val;
      }
    });
