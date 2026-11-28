import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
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
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E3A8A),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF3F6FB),
        useMaterial3: true,
      ),
      home: const PosBillingScreen(),
    );
  }
}

// 1. Data Models
class Product {
  final String id;
  final String name;
  final String category;
  final double price;
  final String? imageBase64;

  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    this.imageBase64,
  });

  Product copyWith({
    String? id,
    String? name,
    String? category,
    double? price,
    String? imageBase64,
    bool clearImage = false,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      price: price ?? this.price,
      imageBase64: clearImage ? null : (imageBase64 ?? this.imageBase64),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'price': price,
        'imageBase64': imageBase64,
      };

  factory Product.fromJson(Map<String, dynamic> json) => Product(
        id: json['id'] as String,
        name: json['name'] as String,
        category: json['category'] as String? ?? 'General',
        price: (json['price'] as num).toDouble(),
        imageBase64: json['imageBase64'] as String?,
      );
}

class CustomerAccount {
  final String id;
  final String name;
  final String phone;
  final double totalPurchases;
  final double balanceDue; // கடன் / பாக்கித் தொகை

  const CustomerAccount({
    required this.id,
    required this.name,
    required this.phone,
    this.totalPurchases = 0.0,
    this.balanceDue = 0.0,
  });

  CustomerAccount copyWith({
    String? id,
    String? name,
    String? phone,
    double? totalPurchases,
    double? balanceDue,
  }) {
    return CustomerAccount(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      totalPurchases: totalPurchases ?? this.totalPurchases,
      balanceDue: balanceDue ?? this.balanceDue,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'totalPurchases': totalPurchases,
        'balanceDue': balanceDue,
      };

  factory CustomerAccount.fromJson(Map<String, dynamic> json) => CustomerAccount(
        id: json['id'] as String,
        name: json['name'] as String,
        phone: json['phone'] as String? ?? '',
        totalPurchases: (json['totalPurchases'] as num?)?.toDouble() ?? 0.0,
        balanceDue: (json['balanceDue'] as num?)?.toDouble() ?? 0.0,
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
  final String? customerId;
  final String customerName;
  final List<CartItem> items;
  final double totalAmount;
  final String paymentMode; // Cash, UPI / QR, Card, Credit (Due)
  final String createdAt;
  final bool isSynced;

  const BillRecord({
    required this.billNumber,
    this.customerId,
    required this.customerName,
    required this.items,
    required this.totalAmount,
    required this.paymentMode,
    required this.createdAt,
    required this.isSynced,
  });

  BillRecord copyWith({bool? isSynced}) {
    return BillRecord(
      billNumber: billNumber,
      customerId: customerId,
      customerName: customerName,
      items: items,
      totalAmount: totalAmount,
      paymentMode: paymentMode,
      createdAt: createdAt,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  Map<String, dynamic> toJson() => {
        'billNumber': billNumber,
        'customerId': customerId,
        'customerName': customerName,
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
      customerId: json['customerId'] as String?,
      customerName: json['customerName'] as String? ?? 'Walk-in Customer',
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

// Helper Widget for Product Image
class ProductThumbnail extends StatelessWidget {
  final String? base64Data;
  final double size;
  final IconData fallbackIcon;

  const ProductThumbnail({
    super.key,
    required this.base64Data,
    this.size = 56,
    this.fallbackIcon = Icons.inventory_2_outlined,
  });

  @override
  Widget build(BuildContext context) {
    Uint8List? bytes;
    if (base64Data != null && base64Data!.isNotEmpty) {
      try {
        bytes = base64Decode(base64Data!);
      } catch (_) {
        bytes = null;
      }
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFE8EEF8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD0DDF2)),
      ),
      clipBehavior: Clip.antiAlias,
      child: bytes != null
          ? Image.memory(bytes, fit: BoxFit.cover)
          : Icon(fallbackIcon, color: const Color(0xFF1E3A8A), size: size * 0.45),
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
  static const String _storageProductsKey = 'mixcom_pos_products_v3';
  static const String _storageCustomersKey = 'mixcom_pos_customers_v3';
  static const String _storageBillsKey = 'mixcom_pos_bills_v3';
  static const String _storageCounterKey = 'mixcom_pos_bill_counter_v3';
  static const String _storageOnlineKey = 'mixcom_pos_is_online_v3';

  static const List<String> _categories = [
    'All',
    'Beverages',
    'Snacks',
    'Print & Services',
    'General',
  ];

  static const List<Product> _defaultProducts = [
    Product(id: 'P1', name: 'Tea / டீ', category: 'Beverages', price: 15.0),
    Product(id: 'P2', name: 'Coffee / காபி', category: 'Beverages', price: 20.0),
    Product(id: 'P3', name: 'Samosa / சமோசா', category: 'Snacks', price: 15.0),
    Product(id: 'P4', name: 'Water Bottle 1L', category: 'Beverages', price: 20.0),
    Product(id: 'P5', name: 'A4 Printout (B&W)', category: 'Print & Services', price: 5.0),
    Product(id: 'P6', name: 'Lamination', category: 'Print & Services', price: 30.0),
  ];

  final ImagePicker _picker = ImagePicker();
  final TextEditingController _searchController = TextEditingController();

  // 0 = Counter Bill, 1 = Customers & Sales, 2 = Items, 3 = History
  int _selectedTab = 0;
  String _selectedCategory = 'All';
  String _searchQuery = '';
  String? _historyCustomerFilterId;

  bool _isOnline = false;
  bool _isSyncing = false;
  bool _isLoadingStorage = true;

  List<Product> _products = List.of(_defaultProducts);
  final List<CustomerAccount> _customers = [];
  String? _selectedCustomerId; // null = Walk-in Customer
  final Map<String, int> _cart = {};
  String _selectedPayment = 'Cash';
  final List<BillRecord> _savedBills = [];
  int _billCounter = 101;

  @override
  void initState() {
    super.initState();
    _loadSavedData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedOnline = prefs.getBool(_storageOnlineKey) ?? false;
      final savedCounter = prefs.getInt(_storageCounterKey) ?? 101;
      final rawProductsJson = prefs.getString(_storageProductsKey);
      final rawCustomersJson = prefs.getString(_storageCustomersKey);
      final rawBillsJson = prefs.getString(_storageBillsKey);

      final loadedProducts = <Product>[];
      if (rawProductsJson != null && rawProductsJson.isNotEmpty) {
        final decoded = jsonDecode(rawProductsJson) as List;
        for (final item in decoded) {
          loadedProducts.add(
            Product.fromJson(Map<String, dynamic>.from(item as Map)),
          );
        }
      }

      final loadedCustomers = <CustomerAccount>[];
      if (rawCustomersJson != null && rawCustomersJson.isNotEmpty) {
        final decoded = jsonDecode(rawCustomersJson) as List;
        for (final item in decoded) {
          loadedCustomers.add(
            CustomerAccount.fromJson(Map<String, dynamic>.from(item as Map)),
          );
        }
      }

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
        _products = loadedProducts.isNotEmpty ? loadedProducts : List.of(_defaultProducts);
        _customers
          ..clear()
          ..addAll(loadedCustomers);
        _savedBills
          ..clear()
          ..addAll(loadedBills);
        _isLoadingStorage = false;
      });

      if (_isOnline) {
        await _syncPendingBills();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingStorage = false;
      });
    }
  }

  Future<void> _persistData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageProductsKey,
        jsonEncode(_products.map((p) => p.toJson()).toList()),
      );
      await prefs.setString(
        _storageCustomersKey,
        jsonEncode(_customers.map((c) => c.toJson()).toList()),
      );
      await prefs.setString(
        _storageBillsKey,
        jsonEncode(_savedBills.map((b) => b.toJson()).toList()),
      );
      await prefs.setInt(_storageCounterKey, _billCounter);
      await prefs.setBool(_storageOnlineKey, _isOnline);
    } catch (_) {}
  }

  CustomerAccount? get _selectedCustomer {
    if (_selectedCustomerId == null) return null;
    try {
      return _customers.firstWhere((c) => c.id == _selectedCustomerId);
    } catch (_) {
      return null;
    }
  }

  List<Product> get _filteredProducts {
    return _products.where((p) {
      final matchesCategory =
          _selectedCategory == 'All' || p.category == _selectedCategory;
      final q = _searchQuery.trim().toLowerCase();
      final matchesSearch = q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q);
      return matchesCategory && matchesSearch;
    }).toList();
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

  // Customer Account Add / Edit Dialog
  Future<void> _openCustomerEditor({CustomerAccount? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final dueCtrl = TextEditingController(
      text: existing != null && existing.balanceDue > 0
          ? existing.balanceDue.toStringAsFixed(0)
          : '',
    );

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'New Customer Account' : 'Edit Customer'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Customer Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone Number',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: dueCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Opening Balance Due / Credit (₹)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              final phone = phoneCtrl.text.trim();
              final due = double.tryParse(dueCtrl.text.trim()) ?? 0.0;

              setState(() {
                if (existing == null) {
                  final created = CustomerAccount(
                    id: 'C${DateTime.now().millisecondsSinceEpoch}',
                    name: name,
                    phone: phone,
                    totalPurchases: 0.0,
                    balanceDue: due < 0 ? 0.0 : due,
                  );
                  _customers.insert(0, created);
                  _selectedCustomerId = created.id;
                } else {
                  final idx = _customers.indexWhere((c) => c.id == existing.id);
                  if (idx != -1) {
                    _customers[idx] = existing.copyWith(
                      name: name,
                      phone: phone,
                      balanceDue: due < 0 ? 0.0 : due,
                    );
                  }
                }
              });

              await _persistData();
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Save Account'),
          ),
        ],
      ),
    );
  }

  // Record Credit Payment / Settle Balance
  Future<void> _openCollectPaymentDialog(CustomerAccount customer) async {
    final amountCtrl = TextEditingController(
      text: customer.balanceDue > 0 ? customer.balanceDue.toStringAsFixed(0) : '',
    );

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Collect Payment • ${customer.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Current Balance Due: ₹${customer.balanceDue.toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount Received (₹)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final paid = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
              if (paid <= 0) return;

              final idx = _customers.indexWhere((c) => c.id == customer.id);
              if (idx != -1) {
                final updatedDue = (_customers[idx].balanceDue - paid);
                setState(() {
                  _customers[idx] = _customers[idx].copyWith(
                    balanceDue: updatedDue < 0 ? 0.0 : updatedDue,
                  );
                });
                await _persistData();
              }

              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Update Balance'),
          ),
        ],
      ),
    );
  }

  Future<void> _openProductEditor({Product? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final priceCtrl = TextEditingController(
      text: existing != null ? existing.price.toStringAsFixed(0) : '',
    );
    String selectedCat = existing?.category ?? 'Beverages';
    String? currentBase64 = existing?.imageBase64;
    bool isPicking = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          Future<void> pickImageFromDevice() async {
            setDialogState(() => isPicking = true);
            try {
              final XFile? picked = await _picker.pickImage(
                source: ImageSource.gallery,
                maxWidth: 600,
                maxHeight: 600,
                imageQuality: 75,
              );
              if (picked != null) {
                final bytes = await picked.readAsBytes();
                setDialogState(() {
                  currentBase64 = base64Encode(bytes);
                });
              }
            } catch (e) {
              if (dialogCtx.mounted) {
                ScaffoldMessenger.of(dialogCtx).showSnackBar(
                  SnackBar(content: Text('Image pick error: $e')),
                );
              }
            } finally {
              if (dialogCtx.mounted) {
                setDialogState(() => isPicking = false);
              }
            }
          }

          return AlertDialog(
            title: Text(existing == null ? 'Add New Item' : 'Edit Item'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      ProductThumbnail(
                        base64Data: currentBase64,
                        size: 76,
                        fallbackIcon: Icons.add_a_photo_outlined,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ElevatedButton.icon(
                              onPressed: isPicking ? null : pickImageFromDevice,
                              icon: const Icon(Icons.upload_file, size: 18),
                              label: Text(isPicking ? 'Loading...' : 'Upload Image'),
                            ),
                            if (currentBase64 != null)
                              TextButton(
                                onPressed: () {
                                  setDialogState(() => currentBase64 = null);
                                },
                                child: const Text(
                                  'Remove Image',
                                  style: TextStyle(color: Colors.red),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Item Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: priceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Price (₹)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedCat,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      border: OutlineInputBorder(),
                    ),
                    items: _categories
                        .where((c) => c != 'All')
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedCat = val);
                      }
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  final price = double.tryParse(priceCtrl.text.trim()) ?? 0.0;
                  if (name.isEmpty || price <= 0) return;

                  setState(() {
                    if (existing == null) {
                      final newId = 'P${DateTime.now().millisecondsSinceEpoch}';
                      _products.insert(
                        0,
                        Product(
                          id: newId,
                          name: name,
                          category: selectedCat,
                          price: price,
                          imageBase64: currentBase64,
                        ),
                      );
                    } else {
                      final idx = _products.indexWhere((p) => p.id == existing.id);
                      if (idx != -1) {
                        _products[idx] = existing.copyWith(
                          name: name,
                          category: selectedCat,
                          price: price,
                          imageBase64: currentBase64,
                          clearImage: currentBase64 == null,
                        );
                      }
                    }
                  });

                  await _persistData();
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                child: const Text('Save Item'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _deleteProduct(Product product) async {
    setState(() {
      _products.removeWhere((p) => p.id == product.id);
      _cart.remove(product.id);
    });
    await _persistData();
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

    // Credit (Due) payment mode requires a registered customer account
    if (_selectedPayment == 'Credit (Due)' && _selectedCustomer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a Customer Account for Credit (Due) bills.'),
        ),
      );
      return;
    }

    final activeCustomer = _selectedCustomer;
    final billTotal = _grandTotal;

    final newBill = BillRecord(
      billNumber: 'BILL-$_billCounter',
      customerId: activeCustomer?.id,
      customerName: activeCustomer?.name ?? 'Walk-in Customer',
      items: List.unmodifiable(items),
      totalAmount: billTotal,
      paymentMode: _selectedPayment,
      createdAt: _formatCurrentTime(),
      isSynced: false,
    );

    setState(() {
      _savedBills.insert(0, newBill);
      _billCounter++;
      _cart.clear();

      if (activeCustomer != null) {
        final cIdx = _customers.indexWhere((c) => c.id == activeCustomer.id);
        if (cIdx != -1) {
          final addedDue = _selectedPayment == 'Credit (Due)' ? billTotal : 0.0;
          _customers[cIdx] = _customers[cIdx].copyWith(
            totalPurchases: _customers[cIdx].totalPurchases + billTotal,
            balanceDue: _customers[cIdx].balanceDue + addedDue,
          );
        }
      }
    });

    await _persistData();

    if (!mounted) return;
    _showReceiptDialog(newBill);

    if (_isOnline) {
      await _syncPendingBills();
    }
  }

  Future<void> _syncPendingBills() async {
    if (!_isOnline || _isSyncing) return;
    final hasPending = _savedBills.any((b) => !b.isSynced);
    if (!hasPending) return;

    setState(() => _isSyncing = true);
    await Future.delayed(const Duration(milliseconds: 1200));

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
              const Text(
                'MiXCOM POS Counter',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              Text('Customer: ${bill.customerName}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              Text('Date: ${bill.createdAt}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
              Text('Payment: ${bill.paymentMode}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const Divider(height: 16),
              ...bill.items.map(
                (item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text('${item.product.name} x${item.quantity}'),
                      ),
                      Text('₹${item.subtotal.toStringAsFixed(2)}'),
                    ],
                  ),
                ),
              ),
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('GRAND TOTAL', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(
                    '₹${bill.totalAmount.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _savedBills.where((b) => !b.isSynced).length;
    final totalSales = _savedBills.fold(0.0, (sum, b) => sum + b.totalAmount);
    final totalCustomerDue = _customers.fold(0.0, (sum, c) => sum + c.balanceDue);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF1E3A8A),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.point_of_sale, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'MiXCOM POS Billing',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                ),
                Text(
                  _isSyncing
                      ? 'Syncing to Cloud...'
                      : _isOnline
                          ? 'Online • Auto-Sync Active'
                          : 'Offline Mode • Local Storage Active',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _isOnline ? Colors.green[700] : Colors.deepOrange[700],
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F6FB),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFDCE4F2)),
            ),
            child: Row(
              children: [
                Text(
                  _isOnline ? 'ONLINE' : 'OFFLINE',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: _isOnline ? Colors.green[800] : Colors.red[800],
                  ),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  height: 28,
                  child: FittedBox(
                    fit: BoxFit.fill,
                    child: Switch(
                      value: _isOnline,
                      onChanged: (val) async {
                        setState(() => _isOnline = val);
                        await _persistData();
                        if (val) {
                          await _syncPendingBills();
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: _isLoadingStorage
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  color: Colors.white,
                  child: Row(
                    children: [
                      _buildNavTab(0, 'Bill'),
                      _buildNavTab(1, 'Customers (${_customers.length})'),
                      _buildNavTab(2, 'Items (${_products.length})'),
                      _buildNavTab(
                        3,
                        pendingCount > 0
                            ? 'Sales (${_savedBills.length})•$pendingCount'
                            : 'Sales (${_savedBills.length})',
                      ),
                    ],
                  ),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  color: const Color(0xFFE8EEF8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total Sales: ₹${totalSales.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                          color: Color(0xFF1E3A8A),
                        ),
                      ),
                      Text(
                        'Customer Due: ₹${totalCustomerDue.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                          color: totalCustomerDue > 0 ? Colors.red[800] : Colors.green[800],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _selectedTab == 0
                      ? _buildBillingTab()
                      : _selectedTab == 1
                          ? _buildCustomersTab()
                          : _selectedTab == 2
                              ? _buildItemsManagerTab()
                              : _buildSalesHistoryTab(),
                ),
              ],
            ),
    );
  }

  Widget _buildNavTab(int index, String title) {
    final active = _selectedTab == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedTab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? const Color(0xFF1E3A8A) : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Center(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12.5,
                color: active ? const Color(0xFF1E3A8A) : Colors.black54,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBillingTab() {
    final visibleProducts = _filteredProducts;

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          // Customer Account Selector Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Row(
              children: [
                const Icon(Icons.person_outline, color: Color(0xFF1E3A8A)),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String?>(
                      isExpanded: true,
                      value: _selectedCustomerId,
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Walk-in Customer'),
                        ),
                        ..._customers.map(
                          (c) => DropdownMenuItem<String?>(
                            value: c.id,
                            child: Text(
                              c.balanceDue > 0
                                  ? '${c.name} (Due: ₹${c.balanceDue.toStringAsFixed(0)})'
                                  : c.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: (val) => setState(() => _selectedCustomerId = val),
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _openCustomerEditor(),
                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Search Input
          TextField(
            controller: _searchController,
            onChanged: (val) => setState(() => _searchQuery = val),
            decoration: InputDecoration(
              hintText: 'Search items...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
            ),
          ),
          const SizedBox(height: 8),

          // Category Chips
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final cat = _categories[index];
                final selected = _selectedCategory == cat;
                return ChoiceChip(
                  label: Text(cat),
                  selected: selected,
                  onSelected: (_) => setState(() => _selectedCategory = cat),
                );
              },
            ),
          ),
          const SizedBox(height: 8),

          // Items List
          Expanded(
            child: visibleProducts.isEmpty
                ? const Center(child: Text('No matching items found.'))
                : ListView.separated(
                    itemCount: visibleProducts.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final product = visibleProducts[index];
                      final qty = _cart[product.id] ?? 0;

                      return Card(
                        elevation: 0.5,
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: qty > 0 ? const Color(0xFF1E3A8A) : Colors.grey.shade200,
                            width: qty > 0 ? 1.4 : 1,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              ProductThumbnail(base64Data: product.imageBase64, size: 58),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      product.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${product.category} • ₹${product.price.toStringAsFixed(0)}',
                                      style: const TextStyle(color: Colors.black54, fontSize: 12.5),
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                children: [
                                  IconButton(
                                    onPressed: () => _decrementItem(product.id),
                                    icon: const Icon(Icons.remove_circle_outline),
                                  ),
                                  Text(
                                    '$qty',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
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

          // Payment Mode Selector (including Credit / Due)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['Cash', 'UPI / QR', 'Card', 'Credit (Due)'].map((mode) {
                final selected = _selectedPayment == mode;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(mode),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedPayment = mode),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),

          // Checkout Footer Card
          Card(
            color: const Color(0xFF1E3A8A),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'GRAND TOTAL • ${_selectedCustomer?.name ?? 'Walk-in'}',
                        style: const TextStyle(fontSize: 11, color: Colors.white70),
                      ),
                      Text(
                        '₹${_grandTotal.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: _cartItems.isEmpty ? null : _saveBill,
                    icon: const Icon(Icons.receipt_long),
                    label: const Text('Save Bill'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF1E3A8A),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomersTab() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Customer Accounts & Credit',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              ElevatedButton.icon(
                onPressed: () => _openCustomerEditor(),
                icon: const Icon(Icons.person_add),
                label: const Text('Add Customer'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _customers.isEmpty
                ? const Center(
                    child: Text(
                      'No customer accounts yet. Tap "Add Customer" to create one.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.separated(
                    itemCount: _customers.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final cust = _customers[index];
                      return Card(
                        color: Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        cust.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      if (cust.phone.isNotEmpty)
                                        Text(
                                          cust.phone,
                                          style: const TextStyle(color: Colors.black54, fontSize: 12.5),
                                        ),
                                    ],
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined, color: Color(0xFF1E3A8A)),
                                    onPressed: () => _openCustomerEditor(existing: cust),
                                  ),
                                ],
                              ),
                              const Divider(height: 14),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Total Sales: ₹${cust.totalPurchases.toStringAsFixed(2)}',
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                  ),
                                  Text(
                                    'Due: ₹${cust.balanceDue.toStringAsFixed(2)}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5,
                                      color: cust.balanceDue > 0 ? Colors.red[700] : Colors.green[700],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  OutlinedButton(
                                    onPressed: () {
                                      setState(() {
                                        _historyCustomerFilterId = cust.id;
                                        _selectedTab = 3;
                                      });
                                    },
                                    child: const Text('View Sales'),
                                  ),
                                  const SizedBox(width: 8),
                                  if (cust.balanceDue > 0)
                                    ElevatedButton(
                                      onPressed: () => _openCollectPaymentDialog(cust),
                                      child: const Text('Collect Due'),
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
        ],
      ),
    );
  }

  Widget _buildItemsManagerTab() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Manage Store Items & Photos',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              ElevatedButton.icon(
                onPressed: () => _openProductEditor(),
                icon: const Icon(Icons.add),
                label: const Text('Add Item'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView.separated(
              itemCount: _products.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = _products[index];
                return Card(
                  color: Colors.white,
                  child: ListTile(
                    leading: ProductThumbnail(base64Data: item.imageBase64, size: 52),
                    title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${item.category} • ₹${item.price.toStringAsFixed(2)}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Edit Item & Photo',
                          icon: const Icon(Icons.edit_outlined, color: Color(0xFF1E3A8A)),
                          onPressed: () => _openProductEditor(existing: item),
                        ),
                        IconButton(
                          tooltip: 'Delete Item',
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: () => _deleteProduct(item),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSalesHistoryTab() {
    final filteredBills = _historyCustomerFilterId == null
        ? _savedBills
        : _savedBills.where((b) => b.customerId == _historyCustomerFilterId).toList();

    final filteredSum = filteredBills.fold(0.0, (sum, b) => sum + b.totalAmount);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Filtered Sales: ₹${filteredSum.toStringAsFixed(2)} (${filteredBills.length} bills)',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              if (_historyCustomerFilterId != null)
                TextButton.icon(
                  onPressed: () => setState(() => _historyCustomerFilterId = null),
                  icon: const Icon(Icons.filter_alt_off, size: 16),
                  label: const Text('All Customers'),
                ),
            ],
          ),
        ),
        Expanded(
          child: filteredBills.isEmpty
              ? const Center(
                  child: Text('No sales records found.', style: TextStyle(color: Colors.grey)),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: filteredBills.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final bill = filteredBills[index];
                    return Card(
                      color: Colors.white,
                      child: ListTile(
                        onTap: () => _showReceiptDialog(bill),
                        title: Text(
                          '${bill.billNumber} • ${bill.customerName}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${bill.createdAt} • ${bill.paymentMode}',
                              style: const TextStyle(fontSize: 12),
                            ),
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
                            const Text('Receipt', style: TextStyle(fontSize: 11, color: Color(0xFF1E3A8A))),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
