import 'package:flutter/material.dart';

class AppCategory {
  final String id;
  final String name;
  final IconData icon;
  final Color color;
  final Color bgColor;
  final bool isIncome;
  final List<String> defaultKeywords;

  const AppCategory({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    required this.bgColor,
    this.isIncome = false,
    this.defaultKeywords = const [],
  });

  // Tappy iOS-inspired color palettes with rich soft pastel backgrounds
  static const List<AppCategory> all = [
    // Expense Categories
    AppCategory(
      id: 'food_dining',
      name: 'Food & Dining',
      icon: Icons.restaurant_rounded,
      color: Color(0xFFFF5722),
      bgColor: Color(0xFFFFECE5),
      defaultKeywords: [
        'swiggy', 'zomato', 'restaurant', 'cafe', 'mcdonald', 'kfc', 'starbucks',
        'burger', 'pizza', 'dine', 'hotel', 'food', 'eats', 'biryani', 'bakery',
        'subway', 'dominos', 'chai', 'tea', 'coffee', 'dhaba', 'canteen', 'mess',
        'tiffin', 'sweets', 'mithai', 'bhojanalaya', 'darshini', 'bakes', 'snacks',
        'juice', 'shakes', 'shawarma', 'kitchen', 'ice cream', 'pizzeria', 'haldiram'
      ],
    ),
    AppCategory(
      id: 'groceries',
      name: 'Groceries',
      icon: Icons.local_grocery_store_rounded,
      color: Color(0xFF2E7D32),
      bgColor: Color(0xFFE8F5E9),
      defaultKeywords: [
        'blinkit', 'zepto', 'instamart', 'bigbasket', 'dmart', 'supermarket',
        'grocery', 'mart', 'kirana', 'spencer', 'more retail', 'vegetables', 'fruits',
        'provision', 'provisions', 'super market', 'sabji', 'mandi', 'dairy', 'milk',
        'amul', 'nandini', 'mother dairy', 'atta', 'flour mill', 'daily needs',
        'kiranawala', 'kiranastores', 'eggs', 'meat', 'poultry', 'fish', 'chicken'
      ],
    ),
    AppCategory(
      id: 'shopping',
      name: 'Shopping',
      icon: Icons.shopping_bag_rounded,
      color: Color(0xFF8E24AA),
      bgColor: Color(0xFFF3E5F5),
      defaultKeywords: [
        'amazon', 'flipkart', 'myntra', 'ajio', 'meesho', 'zara', 'h&m',
        'shopping', 'retail', 'cloth', 'clothes', 'clothing', 'store', 'stores',
        'shop', 'shops', 'fashion', 'fashions', 'mall', 'bazaar', 'bazar',
        'textile', 'textiles', 'garment', 'garments', 'apparel', 'wear', 'dresses',
        'saree', 'sarees', 'silks', 'footwear', 'shoes', 'chappal', 'bata',
        'electronics', 'electricals', 'mobiles', 'mobile shop', 'hardware',
        'general store', 'enterprise', 'enterprises', 'traders', 'trading',
        'stationery', 'fancy store', 'gift', 'gifts', 'novelty', 'collection',
        'collections', 'boutique', 'tailor', 'appliances', 'trends', 'westside',
        'shoppers stop', 'croma', 'vijay sales', 'outlet', 'plaza', 'emporium'
      ],
    ),
    AppCategory(
      id: 'transportation',
      name: 'Transportation',
      icon: Icons.directions_subway_rounded,
      color: Color(0xFF1976D2),
      bgColor: Color(0xFFE3F2FD),
      defaultKeywords: [
        'uber', 'ola', 'rapido', 'metro', 'irctc', 'railway', 'bus', 'auto',
        'taxi', 'toll', 'fastag', 'transit', 'ticket', 'redbus', 'chalo'
      ],
    ),
    AppCategory(
      id: 'fuel',
      name: 'Fuel',
      icon: Icons.local_gas_station_rounded,
      color: Color(0xFFE65100),
      bgColor: Color(0xFFFFF3E0),
      defaultKeywords: [
        'fuel', 'petrol', 'diesel', 'hpcl', 'bpcl', 'iocl', 'indian oil',
        'shell', 'cng', 'gas station', 'filling station', 'petroleum',
        'bharat petroleum', 'hindustan petroleum'
      ],
    ),
    AppCategory(
      id: 'bills_utilities',
      name: 'Bills & Utilities',
      icon: Icons.receipt_long_rounded,
      color: Color(0xFFD32F2F),
      bgColor: Color(0xFFFFEBEE),
      defaultKeywords: [
        'electricity', 'water', 'bescom', 'tneb', 'power', 'broadband', 'wifi',
        'airtel', 'jio', 'vi', 'vodafone', 'gas bill', 'billdesk', 'bbps',
        'recharge', 'utility', 'dth', 'tata play', 'discom', 'piped gas', 'indane'
      ],
    ),
    AppCategory(
      id: 'entertainment',
      name: 'Entertainment',
      icon: Icons.movie_filter_rounded,
      color: Color(0xFFE91E63),
      bgColor: Color(0xFFFCE4EC),
      defaultKeywords: [
        'netflix', 'prime', 'hotstar', 'spotify', 'movie', 'pvr', 'inox',
        'bookmyshow', 'gaming', 'steam', 'playstation', 'cinema', 'disney'
      ],
    ),
    AppCategory(
      id: 'health_medical',
      name: 'Health & Medical',
      icon: Icons.medical_services_rounded,
      color: Color(0xFF00897B),
      bgColor: Color(0xFFE0F2F1),
      defaultKeywords: [
        'pharmacy', 'apollo', '1mg', 'pharmeasy', 'hospital', 'clinic', 'doctor',
        'medicine', 'medicines', 'lab', 'diagnostics', 'dental', 'medplus',
        'healthcare', 'chemist', 'druggist', 'medical store', 'medicals',
        'pathology', 'eyecare', 'optical', 'opticals'
      ],
    ),
    AppCategory(
      id: 'travel',
      name: 'Travel',
      icon: Icons.flight_takeoff_rounded,
      color: Color(0xFF00ACC1),
      bgColor: Color(0xFFE0F7FA),
      defaultKeywords: [
        'makemytrip', 'goibibo', 'flight', 'indigo', 'air india', 'hotel',
        'resort', 'cleartrip', 'airbnb', 'yatra', 'booking.com', 'stay'
      ],
    ),
    AppCategory(
      id: 'education',
      name: 'Education',
      icon: Icons.school_rounded,
      color: Color(0xFF3949AB),
      bgColor: Color(0xFFE8EAF6),
      defaultKeywords: [
        'udemy', 'coursera', 'school', 'college', 'tuition', 'fee', 'books',
        'stationery', 'academy', 'class', 'course', 'exam'
      ],
    ),
    AppCategory(
      id: 'rent',
      name: 'Rent',
      icon: Icons.home_work_rounded,
      color: Color(0xFF5D4037),
      bgColor: Color(0xFFEFEBE9),
      defaultKeywords: ['rent', 'landlord', 'society maintenance', 'flat rent', 'house rent', 'maintenance'],
    ),
    AppCategory(
      id: 'subscriptions',
      name: 'Subscriptions',
      icon: Icons.autorenew_rounded,
      color: Color(0xFF5E35B1),
      bgColor: Color(0xFFEDE7F6),
      defaultKeywords: [
        'subscription', 'apple.com', 'google play', 'youtube premium', 'membership',
        'patreon', 'icloud', 'software', 'recurring'
      ],
    ),
    AppCategory(
      id: 'personal_care',
      name: 'Personal Care',
      icon: Icons.spa_rounded,
      color: Color(0xFFC2185B),
      bgColor: Color(0xFFF8BBD0),
      defaultKeywords: [
        'salon', 'spa', 'barber', 'haircut', 'cosmetics', 'nykaa', 'grooming',
        'gym', 'fitness', 'cult.fit', 'beauty', 'parlour'
      ],
    ),
    AppCategory(
      id: 'other_expenses',
      name: 'Other Expenses',
      icon: Icons.category_rounded,
      color: Color(0xFF546E7A),
      bgColor: Color(0xFFECEFF1),
      defaultKeywords: ['general', 'miscellaneous', 'cash', 'atm', 'other'],
    ),

    // Income Categories
    AppCategory(
      id: 'salary',
      name: 'Salary',
      icon: Icons.payments_rounded,
      color: Color(0xFF2E7D32),
      bgColor: Color(0xFFE8F5E9),
      isIncome: true,
      defaultKeywords: [
        'salary', 'payroll', 'wages', 'stipend', 'employer', 'credited by employer',
        'salary for', 'payout'
      ],
    ),
    AppCategory(
      id: 'income',
      name: 'Income',
      icon: Icons.account_balance_wallet_rounded,
      color: Color(0xFF00897B),
      bgColor: Color(0xFFE0F2F1),
      isIncome: true,
      defaultKeywords: [
        'freelance', 'dividend', 'interest', 'refund', 'cashback', 'bonus',
        'investment', 'reward', 'upi transfer', 'credited', 'received'
      ],
    ),
  ];

  static List<AppCategory> get expenseCategories =>
      all.where((c) => !c.isIncome).toList();

  static List<AppCategory> get incomeCategories =>
      all.where((c) => c.isIncome).toList();

  static AppCategory findByName(String? name) {
    if (name == null || name.trim().isEmpty) {
      return all.firstWhere((c) => c.id == 'other_expenses');
    }
    final normalized = name.trim().toLowerCase();
    for (final cat in all) {
      if (cat.name.toLowerCase() == normalized || cat.id == normalized) {
        return cat;
      }
    }
    // Partial search
    for (final cat in all) {
      if (cat.name.toLowerCase().contains(normalized) ||
          normalized.contains(cat.name.toLowerCase())) {
        return cat;
      }
    }
    return all.firstWhere((c) => c.id == 'other_expenses');
  }

  static IconData iconFor(String? categoryName) {
    return findByName(categoryName).icon;
  }

  static Color colorFor(String? categoryName) {
    return findByName(categoryName).color;
  }

  static Color bgColorFor(String? categoryName) {
    return findByName(categoryName).bgColor;
  }
}
