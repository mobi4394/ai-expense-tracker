# AI Expense Tracker — Smart Personal Finance Management

> **Track. Analyze. Save.**

An offline-first Android personal finance management application built with **Flutter**, **Dart**, **SQLite (`sqflite`)**, **Provider**, **fl_chart**, and **Material Design 3**, featuring professional visual branding and an offline **SQLite-integrated AI Financial Chatbot**.

All financial records and conversation history remain stored strictly on the user's device — no internet connection, external backend, cloud database, or paid AI API is required.

---

## Key Features

### 1. Professional App Branding
- **Official Application Logo:** Integrated into `assets/images/app_logo.png` and featured on the Splash Screen and About Application section.
- **Android Adaptive Launcher Icons:** Generated across all Android mipmap densities (`mdpi` through `xxxhdpi`) plus Android 8+ adaptive icon layers (`mipmap-anydpi-v26/ic_launcher.xml`) via `flutter_launcher_icons`, using a clean text-free emblem crop of the supplied logo for crisp readability at small home-screen sizes.
- **Branded Splash Screen:** Deep navy & emerald launch experience featuring the official logo, `AI Expense Tracker`, tagline `"Track. Analyze. Save."`, and smooth fade transition into the main interface.

### 2. AI Financial Chatbot (SQLite-Integrated & Offline-First)
- **Dedicated AI Assistant Screen** (`lib/screens/ai_assistant/ai_assistant_screen.dart`):
  - Accessible from the main navigation floating assistant action, the Dashboard AppBar, and the prominent **AI Financial Assistant** Dashboard card.
  - Welcome screen with 6 clickable starter questions, dark navy & emerald chat bubbles, AI avatar, timestamps, typing indicator, error handling, keyboard-aware composer, and confirmed Clear Conversation option.
- **Controlled SQLite Financial Tools** (`lib/services/financial_tools_service.dart`):
  - Queries existing `transactions` and `budgets` tables using typed Dart methods (`getTotalIncome`, `getTotalExpenses`, `getCurrentBalance`, `getMonthlyExpenses`, `getExpensesByCategory`, `getRecentTransactions`, `getBudgetStatus`, `getMonthlyComparison`, `getAverageDailyExpenses`, `getHighestExpenseCategory`).
  - Never executes arbitrary SQL and never fabricates financial figures.
- **Hybrid AI Architecture** (`lib/services/ai_chat_service.dart`, `lib/services/ai_intent_service.dart`):
  - Offline natural-language intent classification and response generation transparently documented as local rule-based + SQLite tooling (not pretending to be a generative LLM).
  - Modular `AiChatProvider` and `ExternalLlmAdapter` abstractions prepared for optional future LLM integration behind explicit user consent (no embedded API keys).
- **Transaction Assistant with Explicit Confirmation:**
  - Describe expenses or income naturally (e.g., `"I spent 500 rupees on lunch"` or `"Received 50000 monthly salary"`).
  - Detects amount, type, description, and suggested category via `AiCategorizer`, displaying **`[Confirm Transaction]`** and **`[Cancel]`** buttons.
  - Inserts into SQLite **only** after explicit confirmation, reactively updating Dashboard, Transactions, Budgets, Analytics, and threshold alerts.
- **Local Persisted Chat History:**
  - Stored in the SQLite `chat_messages` table (non-destructively migrated from DB v1 → v2 without touching existing records).
  - Preserved across restarts and independently clearable without modifying financial records.

### 3. Core Personal Finance Suite
- **Reactive Financial Dashboard:** Live `Total Available Balance = Total Income - Total Expenses`, monthly spending & net savings, AI Assistant card, AI Financial Insights, budget progress, 6-month trend bar chart, category donut chart, and recent transactions.
- **Full Transaction CRUD:** Add, edit, view details, delete (with confirmation), search, filter by type/category, sort by date/amount, custom categories, and live offline smart category suggestions.
- **Monthly Budgets & Deduplicated Local Notifications:** Overall monthly limits and category-specific limits with `Remaining = Budget - Spent` progress indicators and local Android alerts at **75%**, **90%**, and **100%** utilization.
- **Analytics & Reports:** Pie chart, Income vs Expense comparison, 6-month spending/cash-flow trends, weekly day-of-week analysis, category rankings, and 5 date filters (`This Week`, `This Month`, `Previous Month`, `This Year`, `Custom`).
- **Settings & Privacy:** Material 3 Light/Dark themes, currency selector (`PKR` default + 7 others), notification toggle, About section with official logo (`v1.1.0`), and confirmed **Clear All Application Data**.

---

## Architecture & Folder Structure

```text
assets/
└── images/
    ├── app_logo.png                        # Official full application logo
    ├── app_launcher_icon.png               # Crisp text-free legacy launcher icon
    ├── app_icon_foreground.png             # Adaptive icon foreground (safe-zone padded)
    └── app_icon_background.png             # Adaptive icon navy-emerald gradient

lib/
├── main.dart                               # App bootstrap, DB v2 init, MultiProvider
├── app/
│   ├── app.dart                            # MaterialApp, SplashScreen & MainNavigationShell
│   ├── routes.dart                         # Named routes (incl. /ai-assistant)
│   └── theme.dart                          # Material 3 Light & Dark Navy/Emerald theme
├── models/
│   ├── transaction_model.dart
│   ├── category_model.dart
│   ├── budget_model.dart
│   └── chat_message_model.dart             # Chat messages & PendingTransactionProposal
├── database/
│   └── database_helper.dart                # SQLite v2 helper & non-destructive migration
├── repositories/
│   ├── transaction_repository.dart
│   ├── category_repository.dart
│   ├── budget_repository.dart
│   └── chat_repository.dart                # Local SQLite chat history repository
├── providers/
│   ├── transaction_provider.dart
│   ├── budget_provider.dart
│   ├── theme_provider.dart
│   └── chat_provider.dart                  # Reactive chat state & confirmed TX commits
├── services/
│   ├── ai_categorizer.dart                 # Offline rule-based category suggestion engine
│   ├── ai_insights_service.dart            # Local financial insights engine
│   ├── ai_intent_service.dart              # Offline intent & NL transaction parser
│   ├── ai_chat_service.dart                # Modular hybrid AI chatbot service
│   ├── financial_tools_service.dart        # Controlled SQLite read-only financial tools
│   └── notification_service.dart           # Deduplicated 75/90/100% local alerts
├── screens/
│   ├── splash/splash_screen.dart
│   ├── dashboard/dashboard_screen.dart
│   ├── ai_assistant/ai_assistant_screen.dart
│   ├── transactions/
│   │   ├── transactions_screen.dart
│   │   ├── add_transaction_screen.dart
│   │   └── transaction_details_screen.dart
│   ├── budgets/
│   │   ├── budgets_screen.dart
│   │   └── add_budget_screen.dart
│   ├── analytics/analytics_screen.dart
│   └── settings/settings_screen.dart
├── widgets/
│   ├── balance_card.dart
│   ├── summary_card.dart
│   ├── transaction_tile.dart
│   ├── expense_chart.dart
│   ├── budget_progress_card.dart
│   ├── ai_insight_card.dart
│   ├── empty_state.dart
│   ├── chat_message_bubble.dart
│   ├── chat_input_field.dart
│   ├── suggested_question_card.dart
│   └── ai_assistant_dashboard_card.dart
└── utils/
    ├── app_constants.dart
    ├── currency_formatter.dart
    └── date_helpers.dart
```

---

## Setup, Testing & Android Build

### Install Dependencies

```bash
flutter pub get
```

### Regenerate Android Launcher Icons (Optional)

```bash
dart run flutter_launcher_icons
```

### Run Static Analysis & Automated Tests

```bash
flutter analyze
flutter test -r expanded
```

### Build Android Release APK

```bash
flutter build apk --release
```

> **Windows Build Note:** The project is configured with a reproducible Adoptium **JDK 21** Gradle daemon toolchain (`android/gradle/gradle-daemon-jvm.properties`), so builds succeed cleanly even if a newer JDK (such as JDK 26) is installed globally. If your Windows shell has malformed `ANDROID_USER_HOME` or `ANDROID_PREFS_ROOT` variables, reset them for the current PowerShell session before building:
> ```powershell
> $env:ANDROID_USER_HOME = "$env:USERPROFILE\.android"
> $env:ANDROID_PREFS_ROOT = "$env:USERPROFILE"
> flutter build apk --release
> ```

Output APK path:

```text
build/app/outputs/flutter-apk/app-release.apk
```

### Install APK on Android Device

- **Direct transfer:** Copy `build/app/outputs/flutter-apk/app-release.apk` to your Android phone, open it, allow installing unknown apps if prompted, and launch **AI Expense Tracker**.
- **Via ADB:**
  ```bash
  adb install -r build/app/outputs/flutter-apk/app-release.apk
  ```

---

## Additional Documentation

- **SQLite Database Schema & v1→v2 Migration:** [`docs/DATABASE.md`](docs/DATABASE.md)
- **Automated Testing & QA Report:** [`docs/TESTING_REPORT.md`](docs/TESTING_REPORT.md)
