import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:background_sms/background_sms.dart';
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
  final List<String> labours = ['வெற்றி', 'கணேசமூர்த்தி', 'அஜித்', 'அழகு'];
  String? selectedLabour;
  String? activeCustomerId;
  Map<String, dynamic>? activeCustomerData;
  bool isExpanded = false;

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

  Future<void> _saveAndSendSMS() async {
    if (activeCustomerId == null || activeCustomerData == null) return;

    double liters = double.tryParse(literInput.startsWith('.') ? '0$literInput' : literInput) ?? 0;
    if (liters <= 0) return;

    final String docId = '${todayDate}_${activeCustomerId}_$session';
    final docRef = FirebaseFirestore.instance.collection('milk_entries').doc(docId);

    final existing = await docRef.get();
    if (existing.exists) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('இவருக்கு ஏற்கனவே இந்த வேளைக்கு பில் போடப்பட்டுவிட்டது!'), backgroundColor: Colors.red),
      );
      return;
    }

    final double rate = (activeCustomerData!['rate'] as num).toDouble();
    final double total = liters * rate;

    await docRef.set({
      'customerId': activeCustomerId,
      'customerName': activeCustomerData!['name'],
      'village': activeCustomerData!['village'],
      'labourName': selectedLabour,
      'session': session,
      'liters': liters,
      'rate': rate,
      'total': total,
      'date': todayDate,
    });

    final String? phone = activeCustomerData!['phone'];
    if (phone != null && phone.trim().isNotEmpty) {
      final String msg = "VRP TRADERS, MILK SHOP\nபெயர்: ${activeCustomerData!['name']}\nதேதி: ${DateFormat('dd/MM/yyyy').format(DateTime.now())} ($session)\nபால்: $liters லிட்டர்\nவிலை: ₹$rate\nதொகை: ₹${total.toStringAsFixed(2)}\nநன்றி!";
      try {
        await BackgroundSms.sendMessage(phoneNumber: phone, message: msg);
      } catch (_) {}
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${activeCustomerData!['name']} - $liters லிட்டர் சேமிக்கப்பட்டது! ✅'), backgroundColor: Colors.green),
    );

    setState(() {
      literInput = '';
      activeCustomerId = null;
      activeCustomerData = null;
      isExpanded = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('VRP MILK SHOP (லேபர்)', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.green[800],
        foregroundColor: Colors.white,
      ),
      body: selectedLabour == null ? _buildLabourSelection() : _buildBillingFlow(),
    );
  }

  Widget _buildLabourSelection() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('உங்களுடைய பெயரைத் தேர்ந்தெடுக்கவும்:', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 15),
          Expanded(
            child: ListView.builder(
              itemCount: labours.length,
              itemBuilder: (context, i) {
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  elevation: 4,
                  child: ListTile(
                    title: Text(labours[i], style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    trailing: const Icon(Icons.arrow_forward_ios),
                    onTap: () => setState(() => selectedLabour = labours[i]),
                  ),
                );
              },
            ),
          )
        ],
      ),
    );
  }

  Widget _buildBillingFlow() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('customers').where('labourName', isEqualTo: selectedLabour).snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snapshot.data!.docs;

        if (docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('இந்த லேபருக்கு கஸ்டமர்கள் இல்லை!'),
                const SizedBox(height: 10),
                ElevatedButton(onPressed: () => setState(() => selectedLabour = null), child: const Text('திரும்பி செல்')),
              ],
            ),
          );
        }

        final firstCust = docs.first;
        final firstId = firstCust.id;
        final firstData = firstCust.data() as Map<String, dynamic>;

        return Column(
          children: [
            Container(
              color: Colors.green[50],
              padding: const EdgeInsets.all(8.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('லேபர்: $selectedLabour', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  TextButton.icon(
                    onPressed: () => setState(() {
                      selectedLabour = null;
                      activeCustomerId = null;
                      activeCustomerData = null;
                    }),
                    icon: const Icon(Icons.logout),
                    label: const Text('மாற்று'),
                  )
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Card(
                      color: Colors.green[100],
                      child: ListTile(
                        title: Text(firstData['name'] ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                        subtitle: Text(firstData['village'] ?? ''),
                        trailing: Icon(isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 30),
                        onTap: () => setState(() {
                          isExpanded = !isExpanded;
                          activeCustomerId = firstId;
                          activeCustomerData = firstData;
                        }),
                      ),
                    ),
                    if (isExpanded)
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: docs.length - 1,
                        itemBuilder: (context, i) {
                          final c = docs[i + 1];
                          final data = c.data() as Map<String, dynamic>;
                          return Card(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            child: ListTile(
                              title: Text(data['name'] ?? '', style: const TextStyle(fontSize: 18)),
                              subtitle: Text(data['village'] ?? ''),
                              onTap: () => setState(() {
                                activeCustomerId = c.id;
                                activeCustomerData = data;
                                isExpanded = false;
                              }),
                            ),
                          );
                        },
                      ),
                    if (activeCustomerId != null) ...[
                      const SizedBox(height: 20),
                      Text('${activeCustomerData!['name']} - ${activeCustomerData!['village']}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.green)),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.green.shade800, width: 3),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          literInput.isEmpty ? '0.00' : literInput,
                          style: const TextStyle(fontSize: 48, fontWeight: FontWeight.bold, letterSpacing: 2),
                        ),
                      ),
                      const SizedBox(height: 20),
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 3,
                        childAspectRatio: 1.5,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        children: [
                          ...['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0'].map((val) => ElevatedButton(
                                onPressed: () => _onKeypadPress(val),
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black, textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                                child: Text(val),
                              )),
                          ElevatedButton(
                            onPressed: () => _onKeypadPress('DEL'),
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, foregroundColor: Colors.white),
                            child: const Icon(Icons.backspace),
                          ),
                          ElevatedButton(
                            onPressed: () => _onKeypadPress('C'),
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white, textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                            child: const Text('C'),
                          ),
                          const SizedBox(),
                          ElevatedButton(
                            onPressed: _saveAndSendSMS,
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.green[800], foregroundColor: Colors.white),
                            child: const Icon(Icons.check, size: 30),
                          ),
                        ],
                      ),
                    ]
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
