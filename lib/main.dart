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
  }

  Future<void> _saveAndSendSms() async {
    final liters = _currentLiters();
    if (selectedLabour == null || activeCustomerId == null || activeCustomerData == null || liters <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('வேலையாள், கஸ்டமர் மற்றும் சரியான லிட்டர் அளவைத் தேர்ந்தெடுக்கவும்')),
      );
      return;
    }

    setState(() => isSaving = true);

    try {
      final customerName = activeCustomerData!['name']?.toString() ?? 'Customer';
      final phone = activeCustomerData!['phone']?.toString() ?? '';
      final rate = _parseRate(activeCustomerData!['rate']);
      final amount = liters * rate;

      await FirebaseFirestore.instance.collection('milk_entries').add({
        'customerId': activeCustomerId,
        'customerName': customerName,
        'phone': phone,
        'labour': selectedLabour,
        'date': todayDate,
        'session': session,
        'liters': liters,
        'rate': rate,
        'amount': amount,
        'timestamp': FieldValue.serverTimestamp(),
      });

      if (phone.isNotEmpty) {
        final msg = 'VRP Milk Shop: $todayDate ($session) பால்: ${liters.toStringAsFixed(2)} L, தொகை: Rs.${amount.toStringAsFixed(2)}. நன்றி!';
        try {
          await telephony.sendSms(to: phone, message: msg);
        } catch (_) {}
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$customerName - ${liters}L பதிவு செய்யப்பட்டது!'), backgroundColor: Colors.green),
      );

      setState(() {
        literInput = '';
        activeCustomerId = null;
        activeCustomerData = null;
        isExpanded = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('பிழை: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  Widget _buildSaveButtonChild() {
    if (isSaving) {
      return const SizedBox(
        height: 20,
        width: 20,
        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
      );
    }
    return const Text('சேமி & SMS அனுப்பு', style: TextStyle(fontSize: 16));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('VRP Milk ($todayDate - $session)'),
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: DropdownButtonFormField<String>(
              value: selectedLabour,
              decoration: const InputDecoration(
                labelText: 'வேலையாள் பெயர் (Labour)',
                border: OutlineInputBorder(),
              ),
              items: labours.map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
              onChanged: (val) => setState(() => selectedLabour = val),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('customers').snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('பிழை: ${snapshot.error}'));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snapshot.data!.docs;
                if (docs.isEmpty) {
                  return const Center(child: Text('கஸ்டமர்கள் யாரும் இல்லை'));
                }
                return ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data() as Map<String, dynamic>;
                    final isSelected = doc.id == activeCustomerId;
                    return Card(
                      color: isSelected ? Colors.green.shade100 : null,
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: ListTile(
                        title: Text(data['name']?.toString() ?? 'பெயர் இல்லை', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('போன்: ${data['phone'] ?? '-'} | விலை: ₹${_parseRate(data['rate'])}'),
                        trailing: isSelected ? const Icon(Icons.check_circle, color: Colors.green) : null,
                        onTap: () {
                          setState(() {
                            activeCustomerId = doc.id;
                            activeCustomerData = data;
                            isExpanded = true;
                            literInput = '';
                          });
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (isExpanded && activeCustomerData != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                border: Border(top: BorderSide(color: Colors.grey.shade400)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${activeCustomerData!['name']} : ${literInput.isEmpty ? "0" : literInput} L',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '₹${(_currentLiters() * _parseRate(activeCustomerData!['rate'])).toStringAsFixed(2)}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.green),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GridView.count(
                    shrinkWrap: true,
                    crossAxisCount: 3,
                    childAspectRatio: 2.5,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                    physics: const NeverScrollableScrollPhysics(),
                    children: ['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0', 'DEL']
                        .map((key) => ElevatedButton(
                              onPressed: () => _onKeypadPress(key),
                              child: Text(key, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _onKeypadPress('C'),
                          child: const Text('Clear'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
