import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const MixcomPosApp());
}

class MixcomPosApp extends StatelessWidget {
  const MixcomPosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MiXCOM POS Billing',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const PosBillingScreen(),
    );
  }
}

// 1. Data Models (JSON Encode / Decode ஆதரவுடன்)
class Product {
  final String id;
  final String name;
  final double price;

  const Product({required this.id, required this.name, required this.price});

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'price': price,
      };

  factory Product.fromJson(Map<String, dynamic> json) => Product(
        id: json['id'] as String,
        name: json['name'] as String,
        price: (json['price'] as num).toDouble(),
      );
}

class CartItem {
  final Product product;
  final int quantity;

  const CartItem({required this.product, required this.quantity});

  double get subtotal => product.price * quantity;

  Map<String, dynamic> toJson() => {
        'product': product.toJson(),
        'quantity': quantity,
      };

  factory CartItem.fromJson(Map<String, dynamic> json) => CartItem(
        product: Product.fromJson(Map<String, dynamic>.from(json['product'] as Map)),
        quantity: json['quantity'] as int,
      );
}

class BillRecord {
  final String billNumber;
  final List<CartItem> items;
  final double totalAmount;
  final String paymentMode;
  final String createdAt;
  final bool isSynced;

  const BillRecord({
    required this.billNumber,
    required this.items,
    required this.totalAmount,
    required this.paymentMode,
    required this.createdAt,
    required this.isSynced,
  });

  BillRecord copyWith({bool? isSynced}) {
    return BillRecord(
      billNumber: billNumber,
      items: items,
      totalAmount: totalAmount,
      paymentMode: paymentMode,
      createdAt: createdAt,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  Map<String, dynamic> toJson() => {
        'billNumber': billNumber,
        'items': items.map((e) => e.toJson()).toList(),
        'totalAmount': totalAmount,
        'paymentMode': paymentMode,
        'createdAt': createdAt,
        'isSynced': isSynced,
      };

  factory BillRecord.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List? ?? []);
    return BillRecord(
      billNumber: json['billNumber'] as String,
      items: rawItems
          .map((e) => CartItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      totalAmount: (json['totalAmount'] as num).toDouble(),
      paymentMode: json['paymentMode'] as String,
      createdAt: json['createdAt'] as String,
      isSynced: json['isSynced'] as bool? ?? false,
    );
  }
}

// 2. Main POS Screen
class PosBillingScreen extends StatefulWidget {
  const PosBillingScreen({super.key});

  @override
  State<PosBillingScreen> createState() => _PosBillingScreenState();
}

class _PosBillingScreenState extends State<PosBillingScreen> {
  static const String _storageBillsKey = 'mixcom_pos_bills_v1';
  static const String _storageCounterKey = 'mixcom_pos_bill_counter_v1';
  static const String _storageOnlineKey = 'mixcom_pos_is_online_v1';

  final List<Product> _products = const [
    Product(id: 'P1', name: 'Tea / டீ', price: 15.0),
    Product(id: 'P2', name: 'Coffee / காபி', price: 20.0),
    Product(id: 'P3', name: 'Samosa / சமோசா', price: 15.0),
    Product(id: 'P4', name: 'Water Bottle 1L', price: 20.0),
    Product(id: 'P5', name: 'A4 Printout (B&W)', price: 5.0),
    Product(id: 'P6', name: 'Lamination', price: 30.0),
  ];

  int _selectedTab = 0; // 0 = Billing, 1 = History
  bool _isOnline = false;
  bool _isSyncing = false;
  bool _isLoadingStorage = true;

  final Map<String, int> _cart = {};
  String _selectedPayment = 'Cash';
  final List<BillRecord> _savedBills = [];
  int _billCounter = 101;

  @override
  void initState() {
    super.initState();
    _loadSavedData();
  }

  // 3. ஆப் / வெப்சைட் திறக்கும்போது Local Storage-லிருந்து பில்களைப் படிப்பது
  Future<void> _loadSavedData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedOnline = prefs.getBool(_storageOnlineKey) ?? false;
      final savedCounter = prefs.getInt(_storageCounterKey) ?? 101;
      final rawBillsJson = prefs.getString(_storageBillsKey);

      final loadedBills = <BillRecord>[];
      if (rawBillsJson != null && rawBillsJson.isNotEmpty) {
        final decoded = jsonDecode(rawBillsJson) as List;
        for (final item in decoded) {
          loadedBills.add(
            BillRecord.fromJson(Map<String, dynamic>.from(item as Map)),
          );
        }
      }

      if (!mounted) return;
      setState(() {
        _isOnline = savedOnline;
        _billCounter = savedCounter;
        _savedBills
          ..clear()
          ..addAll(loadedBills);
        _isLoadingStorage = false;
      });

      if (_isOnline) {
        _syncPendingBills();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingStorage = false;
      });
    }
  }

  // 4. ஒவ்வொரு மாற்றமும் Local Storage-ல் சேமிப்பது
  Future<void> _persistData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encodedBills = jsonEncode(
        _savedBills.map((b) => b.toJson()).toList(),
      );
      await prefs.setString(_storageBillsKey, encodedBills);
      await prefs.setInt(_storageCounterKey, _billCounter);
      await prefs.setBool(_storageOnlineKey, _isOnline);
    } catch (_) {
      // Storage error handled gracefully
    }
  }

  List<CartItem> get _cartItems {
    final list = <CartItem>[];
    for (final product in _products) {
      final qty = _cart[product.id] ?? 0;
      if (qty > 0) {
        list.add(CartItem(product: product, quantity: qty));
      }
    }
    return list;
  }

  double get _grandTotal {
    return _cartItems.fold(0.0, (sum, item) => sum + item.subtotal);
  }

  void _incrementItem(String productId) {
    setState(() {
      _cart[productId] = (_cart[productId] ?? 0) + 1;
    });
  }

  void _decrementItem(String productId) {
    setState(() {
      final current = _cart[productId] ?? 0;
      if (current > 1) {
        _cart[productId] = current - 1;
      } else {
        _cart.remove(productId);
      }
    });
  }

  String _formatCurrentTime() {
    final now = DateTime.now();
    final day = now.day.toString().padLeft(2, '0');
    final month = now.month.toString().padLeft(2, '0');
    final hour24 = now.hour;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = (hour24 % 12 == 0 ? 12 : hour24 % 12).toString().padLeft(2, '0');
    final minute = now.minute.toString().padLeft(2, '0');
    return '$day/$month/${now.year} $hour12:$minute $period';
  }

  Future<void> _saveBill() async {
    final items = _cartItems;
    if (items.isEmpty) return;

    final newBill = BillRecord(
      billNumber: 'BILL-$_billCounter',
      items: List.unmodifiable(items),
      totalAmount: _grandTotal,
      paymentMode: _selectedPayment,
      createdAt: _formatCurrentTime(),
      isSynced: false, // முதலில் Local-ல் சேமிக்கும்போது false
    );

    setState(() {
      _savedBills.insert(0, newBill);
      _billCounter++;
      _cart.clear();
    });

    await _persistData();

    if (!mounted) return;
    _showReceiptDialog(newBill);

    if (_isOnline) {
      await _syncPendingBills();
    }
  }

  // 5. Auto-Sync Logic: Online வந்ததும் isSynced = true ஆக மாற்றி Local Storage-லும் அப்டேட் செய்யும்
  Future<void> _syncPendingBills() async {
    if (!_isOnline || _isSyncing) return;
    final hasPending = _savedBills.any((b) => !b.isSynced);
    if (!hasPending) return;

    setState(() {
      _isSyncing = true;
    });

    // இங்கே தான் உண்மையான Supabase REST / HTTP Sync நடக்கும்
    await Future.delayed(const Duration(milliseconds: 1500));

    if (!mounted) return;
    setState(() {
      for (int i = 0; i < _savedBills.length; i++) {
        if (!_savedBills[i].isSynced) {
          _savedBills[i] = _savedBills[i].copyWith(isSynced: true);
        }
      }
      _isSyncing = false;
    });

    await _persistData();
  }

  void _showReceiptDialog(BillRecord bill) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Receipt • ${bill.billNumber}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Date: ${bill.createdAt}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
              Text('Payment: ${bill.paymentMode}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const Divider(height: 16),
              ...bill.items.map(
                (item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${item.product.name} x${item.quantity}'),
                      Text('₹${item.subtotal.toStringAsFixed(2)}'),
                    ],
                  ),
                ),
              ),
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('TOTAL', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(
                    '₹${bill.totalAmount.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Print / Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _savedBills.where((b) => !b.isSynced).length;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('MiXCOM POS Billing', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            Text(
              _isSyncing
                  ? 'Syncing to Cloud...'
                  : _isOnline
                      ? 'Online • Auto-Sync Active'
                      : 'Offline Mode • Saving Locally',
              style: TextStyle(
                fontSize: 12,
                color: _isOnline ? Colors.green[800] : Colors.red[800],
              ),
            ),
          ],
        ),
        actions: [
          Row(
            children: [
              Text(
                _isOnline ? 'ON' : 'OFF',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              Switch(
                value: _isOnline,
                onChanged: (val) async {
                  setState(() {
                    _isOnline = val;
                  });
                  await _persistData();
                  if (val) {
                    await _syncPendingBills();
                  }
                },
              ),
            ],
          ),
        ],
      ),
      body: _isLoadingStorage
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _selectedTab = 0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: _selectedTab == 0 ? Colors.indigo : Colors.transparent,
                                width: 2.5,
                              ),
                            ),
                          ),
                          child: const Center(
                            child: Text('New Bill', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _selectedTab = 1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: _selectedTab == 1 ? Colors.indigo : Colors.transparent,
                                width: 2.5,
                              ),
                            ),
                          ),
                          child: Center(
                            child: Text(
                              pendingCount > 0
                                  ? 'History (${_savedBills.length}) • $pendingCount Pending'
                                  : 'History (${_savedBills.length})',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: _selectedTab == 0 ? _buildBillingTab() : _buildHistoryTab(),
                ),
              ],
            ),
    );
  }

  Widget _buildBillingTab() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Select Items', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.separated(
              itemCount: _products.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final product = _products[index];
                final qty = _cart[product.id] ?? 0;

                return Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(product.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                            Text('₹${product.price.toStringAsFixed(0)}', style: const TextStyle(color: Colors.black54)),
                          ],
                        ),
                        Row(
                          children: [
                            IconButton(
                              onPressed: () => _decrementItem(product.id),
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                            Text(
                              '$qty',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            IconButton(
                              onPressed: () => _incrementItem(product.id),
                              icon: const Icon(Icons.add_circle_outline),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: ['Cash', 'UPI / QR', 'Card'].map((mode) {
              final selected = _selectedPayment == mode;
              return ChoiceChip(
                label: Text(mode),
                selected: selected,
                onSelected: (_) => setState(() => _selectedPayment = mode),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          Card(
            color: Colors.indigo[50],
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Grand Total', style: TextStyle(fontSize: 12)),
                      Text(
                        '₹${_grandTotal.toStringAsFixed(2)}',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  ElevatedButton(
                    onPressed: _cartItems.isEmpty ? null : _saveBill,
                    child: const Text('Save & Print Bill'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTab() {
    if (_savedBills.isEmpty) {
      return const Center(child: Text('No bills saved yet.', style: TextStyle(color: Colors.grey)));
    }

    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: _savedBills.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final bill = _savedBills[index];

        return Card(
          child: ListTile(
            onTap: () => _showReceiptDialog(bill),
            title: Text(bill.billNumber, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${bill.createdAt} • ${bill.paymentMode}', style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      bill.isSynced ? Icons.check_circle : Icons.sync,
                      size: 15,
                      color: bill.isSynced ? Colors.green[700] : Colors.orange[800],
                    ),
                    const SizedBox(width: 4),
                    Text(
                      bill.isSynced ? 'Synced to Cloud' : 'Pending Sync (Offline)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: bill.isSynced ? Colors.green[700] : Colors.orange[800],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '₹${bill.totalAmount.toStringAsFixed(2)}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const Text('Receipt', style: TextStyle(fontSize: 11, color: Colors.indigo)),
              ],
            ),
          ),
        );
      },
    );
  }
}
