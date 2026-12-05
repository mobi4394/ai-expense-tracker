import '../utils/app_constants.dart';

/// Output of the offline expense/income categorization engine.
class CategorySuggestion {
  const CategorySuggestion({
    required this.category,
    required this.transactionType,
    required this.confidence,
    required this.matchedKeywords,
    required this.isFallback,
    this.alternatives = const [],
  });

  final String category;
  final String transactionType;
  final double confidence; // 0.0 to 1.0
  final List<String> matchedKeywords;
  final bool isFallback;
  final List<CategoryScore> alternatives;

  int get confidencePercent => (confidence * 100).round().clamp(0, 100);
}

class CategoryScore {
  const CategoryScore({
    required this.category,
    required this.score,
    required this.matchedKeywords,
  });

  final String category;
  final double score;
  final List<String> matchedKeywords;
}

/// Modular abstraction allowing the local rule-based categorizer to be replaced
/// or augmented with an on-device ML model (e.g. TFLite) in a future version.
abstract class ExpenseCategorizer {
  CategorySuggestion suggestCategory(
    String description, {
    required String transactionType,
  });

  /// Records a manual user override so future adaptive models can learn locally.
  void recordManualCorrection({
    required String description,
    required String suggestedCategory,
    required String chosenCategory,
    required String transactionType,
  });
}

class _CategoryRuleSet {
  const _CategoryRuleSet({
    required this.category,
    required this.type,
    required this.phrases,
    required this.keywords,
  });

  final String category;
  final String type;

  /// Multi-word phrases weighted higher than single keywords.
  final Map<String, double> phrases;

  /// Single-word or token keywords with domain weights.
  final Map<String, double> keywords;
}

/// Offline rule-based intelligent categorization engine.
///
/// NOTE: This version uses deterministic local keyword/phrase scoring rather
/// than a trained machine-learning model or cloud AI API. It works 100% offline
/// and exposes the [ExpenseCategorizer] interface for future ML upgrades.
class AiCategorizer implements ExpenseCategorizer {
  AiCategorizer();

  /// Optional in-session local user preference map (`normalized token -> category`)
  /// updated when the user overrides a suggestion, kept strictly in memory/local.
  final Map<String, String> _manualOverrides = {};

  static const List<_CategoryRuleSet> _rules = [
    // --- EXPENSE CATEGORIES ---
    _CategoryRuleSet(
      category: 'Food & Groceries',
      type: AppConstants.typeExpense,
      phrases: {
        'fast food': 3.0,
        'food delivery': 3.0,
        'grocery shopping': 3.2,
        'coffee shop': 2.8,
        'ice cream': 2.6,
        'fried chicken': 2.8,
        'street food': 2.6,
        'milk and bread': 3.0,
        'fruits and vegetables': 3.0,
        'super market': 2.8,
      },
      keywords: {
        'grocery': 2.5,
        'groceries': 2.6,
        'supermarket': 2.5,
        'mart': 1.8,
        'imtiaz': 2.4,
        'carrefour': 2.4,
        'metro': 1.6,
        'food': 2.2,
        'foodpanda': 2.8,
        'restaurant': 2.6,
        'cafe': 2.4,
        'coffee': 2.2,
        'tea': 1.8,
        'chai': 2.2,
        'breakfast': 2.5,
        'lunch': 2.5,
        'dinner': 2.5,
        'snack': 2.0,
        'snacks': 2.0,
        'pizza': 2.5,
        'burger': 2.5,
        'biryani': 2.6,
        'karahi': 2.6,
        'kebab': 2.4,
        'shawarma': 2.5,
        'bakery': 2.4,
        'bread': 2.0,
        'milk': 2.0,
        'eggs': 2.0,
        'chicken': 2.2,
        'meat': 2.2,
        'mutton': 2.2,
        'beef': 2.2,
        'vegetable': 2.2,
        'vegetables': 2.2,
        'fruit': 2.2,
        'fruits': 2.2,
        'rice': 2.0,
        'flour': 2.0,
        'atta': 2.2,
        'sugar': 1.8,
        'drink': 1.8,
        'juice': 2.0,
        'water': 1.4,
        'meal': 2.3,
        'kfc': 2.5,
        'mcdonalds': 2.5,
        'subway': 2.2,
        'canteen': 2.4,
        'mess': 2.2,
      },
    ),
    _CategoryRuleSet(
      category: 'Transport',
      type: AppConstants.typeExpense,
      phrases: {
        'uber ride': 3.2,
        'careem ride': 3.2,
        'indrive ride': 3.2,
        'bus ticket': 3.0,
        'train ticket': 3.0,
        'flight ticket': 3.0,
        'car wash': 2.6,
        'oil change': 2.8,
        'bike repair': 2.8,
        'car repair': 2.8,
        'toll tax': 2.8,
        'fuel refill': 3.0,
        'petrol pump': 3.0,
      },
      keywords: {
        'uber': 2.8,
        'careem': 2.8,
        'indrive': 2.8,
        'yango': 2.8,
        'bykea': 2.8,
        'taxi': 2.6,
        'cab': 2.5,
        'ride': 2.0,
        'rickshaw': 2.8,
        'bus': 2.4,
        'van': 2.0,
        'train': 2.5,
        'flight': 2.5,
        'airline': 2.5,
        'ticket': 1.6,
        'petrol': 2.8,
        'diesel': 2.8,
        'fuel': 2.7,
        'gasoline': 2.7,
        'cng': 2.6,
        'parking': 2.5,
        'toll': 2.4,
        'commute': 2.5,
        'transport': 2.6,
        'fare': 2.4,
        'mechanic': 2.4,
        'tyre': 2.4,
        'tire': 2.4,
        'bike': 1.8,
        'car': 1.6,
      },
    ),
    _CategoryRuleSet(
      category: 'Shopping',
      type: AppConstants.typeExpense,
      phrases: {
        'new shoes': 3.0,
        'online shopping': 3.2,
        'mobile phone': 2.6,
        'smart watch': 2.6,
        'winter jacket': 2.8,
      },
      keywords: {
        'shopping': 2.8,
        'shop': 1.8,
        'shoes': 2.6,
        'sneakers': 2.6,
        'sandals': 2.5,
        'clothes': 2.6,
        'clothing': 2.6,
        'shirt': 2.5,
        'tshirt': 2.5,
        'jeans': 2.5,
        'pants': 2.5,
        'dress': 2.5,
        'jacket': 2.5,
        'kurta': 2.6,
        'shalwar': 2.5,
        'suit': 2.2,
        'bag': 2.2,
        'backpack': 2.4,
        'watch': 2.3,
        'headphones': 2.5,
        'earbuds': 2.5,
        'charger': 2.3,
        'laptop': 2.2,
        'phone': 2.0,
        'gadget': 2.4,
        'electronics': 2.5,
        'daraz': 2.7,
        'amazon': 2.7,
        'mall': 2.4,
        'outfit': 2.4,
        'accessories': 2.3,
        'gift': 1.9,
        'furniture': 2.4,
        'purchased': 1.4,
        'bought': 1.0,
      },
    ),
    _CategoryRuleSet(
      category: 'Bills & Utilities',
      type: AppConstants.typeExpense,
      phrases: {
        'electricity bill': 3.5,
        'electric bill': 3.5,
        'gas bill': 3.4,
        'water bill': 3.4,
        'internet bill': 3.4,
        'wifi bill': 3.4,
        'mobile load': 3.0,
        'mobile package': 3.0,
        'phone bill': 3.2,
        'utility bill': 3.4,
        'bill payment': 3.0,
        'sui gas': 3.2,
      },
      keywords: {
        'electricity': 2.9,
        'electric': 2.5,
        'bill': 2.4,
        'bills': 2.5,
        'utility': 2.8,
        'utilities': 2.8,
        'wapda': 3.0,
        'lesco': 3.0,
        'iesco': 3.0,
        'mepco': 3.0,
        'kelectric': 3.0,
        'ssgc': 2.9,
        'sngpl': 2.9,
        'internet': 2.6,
        'wifi': 2.6,
        'broadband': 2.6,
        'ptcl': 2.9,
        'nayatel': 2.9,
        'stormfiber': 2.9,
        'jazz': 2.2,
        'zong': 2.3,
        'telenor': 2.3,
        'ufone': 2.3,
        'recharge': 2.5,
        'postpaid': 2.6,
        'prepaid': 2.5,
        'easyload': 2.7,
        'sim': 2.0,
        'gas': 2.0,
        'maintenance': 1.8,
      },
    ),
    _CategoryRuleSet(
      category: 'Education',
      type: AppConstants.typeExpense,
      phrases: {
        'tuition fee': 3.4,
        'semester fee': 3.5,
        'university fee': 3.5,
        'school fee': 3.4,
        'exam fee': 3.2,
        'online course': 3.0,
        'course fee': 3.2,
        'study material': 2.8,
      },
      keywords: {
        'education': 2.8,
        'tuition': 2.9,
        'university': 2.4,
        'college': 2.4,
        'school': 2.4,
        'semester': 2.6,
        'fee': 2.0,
        'fees': 2.2,
        'course': 2.5,
        'udemy': 2.8,
        'coursera': 2.8,
        'book': 2.3,
        'books': 2.5,
        'textbook': 2.7,
        'notebook': 2.4,
        'stationery': 2.7,
        'pen': 1.8,
        'printing': 2.2,
        'photocopy': 2.4,
        'assignment': 2.3,
        'exam': 2.4,
        'workshop': 2.3,
        'seminar': 2.3,
        'academy': 2.5,
        'library': 2.4,
      },
    ),
    _CategoryRuleSet(
      category: 'Entertainment',
      type: AppConstants.typeExpense,
      phrases: {
        'movie ticket': 3.3,
        'video game': 3.0,
        'theme park': 3.0,
        'bowling alley': 3.0,
        'concert ticket': 3.2,
      },
      keywords: {
        'entertainment': 2.8,
        'movie': 2.7,
        'movies': 2.7,
        'cinema': 2.8,
        'netflix': 3.0,
        'spotify': 2.9,
        'youtube': 2.4,
        'prime': 2.0,
        'subscription': 2.2,
        'game': 2.5,
        'games': 2.5,
        'gaming': 2.7,
        'playstation': 2.8,
        'xbox': 2.8,
        'steam': 2.6,
        'concert': 2.7,
        'bowling': 2.6,
        'snooker': 2.6,
        'cricket': 2.1,
        'outing': 2.4,
        'hangout': 2.4,
        'picnic': 2.5,
        'party': 2.3,
        'trip': 2.2,
        'tour': 2.2,
        'park': 1.8,
      },
    ),
    _CategoryRuleSet(
      category: 'Health',
      type: AppConstants.typeExpense,
      phrases: {
        'doctor visit': 3.4,
        'blood test': 3.3,
        'lab test': 3.3,
        'dental checkup': 3.4,
        'medical store': 3.3,
        'health insurance': 3.2,
      },
      keywords: {
        'health': 2.7,
        'medical': 2.8,
        'medicine': 2.9,
        'medicines': 2.9,
        'pharmacy': 2.9,
        'chemist': 2.7,
        'doctor': 2.8,
        'clinic': 2.8,
        'hospital': 2.9,
        'dentist': 2.8,
        'dental': 2.7,
        'checkup': 2.6,
        'lab': 2.2,
        'xray': 2.7,
        'vitamin': 2.4,
        'vitamins': 2.4,
        'tablet': 2.0,
        'syrup': 2.4,
        'surgery': 2.9,
        'therapy': 2.6,
        'optician': 2.6,
        'glasses': 2.3,
        'gym': 2.2,
        'fitness': 2.3,
      },
    ),
    _CategoryRuleSet(
      category: 'Rent',
      type: AppConstants.typeExpense,
      phrases: {
        'house rent': 3.6,
        'room rent': 3.6,
        'hostel rent': 3.6,
        'hostel fee': 3.3,
        'apartment rent': 3.6,
        'flat rent': 3.6,
        'monthly rent': 3.5,
        'office rent': 3.5,
      },
      keywords: {
        'rent': 3.2,
        'rental': 2.8,
        'hostel': 2.7,
        'landlord': 2.9,
        'lease': 2.8,
        'apartment': 2.3,
        'flat': 2.2,
        'mortgage': 2.9,
        'accommodation': 2.7,
        'boarding': 2.5,
      },
    ),
    _CategoryRuleSet(
      category: 'Personal Care',
      type: AppConstants.typeExpense,
      phrases: {
        'hair cut': 3.2,
        'beauty salon': 3.3,
        'skin care': 3.2,
        'dry cleaning': 2.9,
      },
      keywords: {
        'haircut': 3.0,
        'barber': 3.0,
        'salon': 2.9,
        'parlour': 2.9,
        'parlor': 2.9,
        'spa': 2.8,
        'skincare': 2.9,
        'shampoo': 2.7,
        'soap': 2.4,
        'perfume': 2.7,
        'cosmetics': 2.8,
        'makeup': 2.8,
        'grooming': 2.8,
        'laundry': 2.7,
        'lotion': 2.6,
        'cream': 2.2,
        'toothpaste': 2.5,
        'deodorant': 2.6,
        'trim': 2.3,
        'shave': 2.5,
      },
    ),

    // --- INCOME CATEGORIES ---
    _CategoryRuleSet(
      category: 'Salary',
      type: AppConstants.typeIncome,
      phrases: {
        'monthly salary': 3.6,
        'pay check': 3.3,
        'office salary': 3.5,
        'intern stipend': 3.3,
        'annual bonus': 3.2,
      },
      keywords: {
        'salary': 3.4,
        'paycheck': 3.2,
        'payroll': 3.2,
        'wages': 3.0,
        'wage': 2.8,
        'stipend': 3.0,
        'bonus': 2.7,
        'allowance': 2.4,
        'overtime': 2.5,
        'internship': 2.6,
        'pay': 1.8,
        'job': 2.1,
      },
    ),
    _CategoryRuleSet(
      category: 'Freelancing',
      type: AppConstants.typeIncome,
      phrases: {
        'freelance project': 3.6,
        'client payment': 3.3,
        'web design': 2.8,
        'app development': 2.9,
        'logo design': 2.9,
      },
      keywords: {
        'freelance': 3.4,
        'freelancing': 3.4,
        'upwork': 3.3,
        'fiverr': 3.3,
        'toptal': 3.2,
        'client': 2.5,
        'contract': 2.4,
        'project': 2.2,
        'consulting': 2.8,
        'consultancy': 2.8,
        'gig': 2.7,
        'commission': 2.5,
        'milestone': 2.5,
        'remote': 2.0,
      },
    ),
    _CategoryRuleSet(
      category: 'Business',
      type: AppConstants.typeIncome,
      phrases: {
        'shop sales': 3.4,
        'store revenue': 3.4,
        'business profit': 3.5,
        'product sale': 3.2,
      },
      keywords: {
        'business': 3.2,
        'profit': 3.0,
        'revenue': 3.0,
        'sales': 3.0,
        'sale': 2.6,
        'shop': 2.2,
        'store': 2.2,
        'invoice': 2.5,
        'order': 2.1,
        'orders': 2.3,
        'resale': 2.6,
        'trading': 2.7,
        'venture': 2.6,
        'dividend': 2.6,
        'rental': 2.3,
      },
    ),
    _CategoryRuleSet(
      category: 'Gift',
      type: AppConstants.typeIncome,
      phrases: {
        'birthday gift': 3.5,
        'eid gift': 3.5,
        'pocket money': 3.3,
        'family support': 2.9,
        'wedding gift': 3.4,
      },
      keywords: {
        'gift': 3.4,
        'eidi': 3.4,
        'birthday': 2.8,
        'present': 2.5,
        'reward': 2.4,
        'prize': 2.6,
        'scholarship': 2.5,
        'parents': 2.5,
        'dad': 2.4,
        'mom': 2.4,
        'family': 2.2,
        'cashback': 2.3,
        'tip': 2.3,
      },
    ),
  ];

  @override
  CategorySuggestion suggestCategory(
    String description, {
    required String transactionType,
  }) {
    final normalized = _normalize(description);
    final fallbackCategory = transactionType == AppConstants.typeIncome
        ? 'Other Income'
        : 'Other';

    if (normalized.isEmpty) {
      return CategorySuggestion(
        category: fallbackCategory,
        transactionType: transactionType,
        confidence: 0.0,
        matchedKeywords: const [],
        isFallback: true,
      );
    }

    // Check explicit local manual correction memory first.
    final overrideKey = '$transactionType::$normalized';
    final overridden = _manualOverrides[overrideKey];
    if (overridden != null) {
      return CategorySuggestion(
        category: overridden,
        transactionType: transactionType,
        confidence: 0.95,
        matchedKeywords: const ['previous selection'],
        isFallback: false,
      );
    }

    final tokens = normalized.split(' ').where((t) => t.isNotEmpty).toList();
    final tokenSet = tokens.toSet();
    final scopedRules = _rules.where((r) => r.type == transactionType).toList();

    final scored = <CategoryScore>[];

    for (final rule in scopedRules) {
      double score = 0.0;
      final matched = <String>[];

      // 1. Multi-word phrase matches.
      for (final entry in rule.phrases.entries) {
        if (normalized.contains(entry.key)) {
          score += entry.value;
          matched.add(entry.key);
        }
      }

      // 2. Exact token & partial stem matches.
      for (final entry in rule.keywords.entries) {
        final keyword = entry.key;
        if (tokenSet.contains(keyword)) {
          score += entry.value;
          if (!matched.contains(keyword)) {
            matched.add(keyword);
          }
        } else if (keyword.length >= 4 &&
            tokens.any((t) => t.startsWith(keyword) || keyword.startsWith(t) && t.length >= 4)) {
          score += entry.value * 0.72;
          if (!matched.contains(keyword)) {
            matched.add(keyword);
          }
        }
      }

      // Bonus when multiple distinct keywords agree on the same category.
      if (matched.length >= 2) {
        score += 0.65 * (matched.length - 1);
      }

      if (score > 0) {
        scored.add(
          CategoryScore(
            category: rule.category,
            score: score,
            matchedKeywords: matched,
          ),
        );
      }
    }

    if (scored.isEmpty) {
      return CategorySuggestion(
        category: fallbackCategory,
        transactionType: transactionType,
        confidence: 0.20,
        matchedKeywords: const [],
        isFallback: true,
      );
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    final best = scored.first;
    final runnerUpScore = scored.length > 1 ? scored[1].score : 0.0;

    // Confidence scales smoothly with match strength and margin over runner-up.
    final strengthFactor = (best.score / (best.score + 1.8)).clamp(0.0, 1.0);
    final marginFactor = runnerUpScore <= 0
        ? 1.0
        : ((best.score - runnerUpScore) / best.score).clamp(0.25, 1.0);
    final confidence =
        (0.45 + 0.52 * strengthFactor * (0.6 + 0.4 * marginFactor))
            .clamp(0.35, 0.98);

    return CategorySuggestion(
      category: best.category,
      transactionType: transactionType,
      confidence: confidence,
      matchedKeywords: best.matchedKeywords,
      isFallback: false,
      alternatives: scored.skip(1).take(2).toList(),
    );
  }

  @override
  void recordManualCorrection({
    required String description,
    required String suggestedCategory,
    required String chosenCategory,
    required String transactionType,
  }) {
    final normalized = _normalize(description);
    if (normalized.isEmpty || suggestedCategory == chosenCategory) return;
    _manualOverrides['$transactionType::$normalized'] = chosenCategory;
  }

  String _normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
