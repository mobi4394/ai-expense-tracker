# SQLite Database Documentation

## Overview

- **Database File Name:** `ai_expense_tracker.db`
- **Database Version:** `2` (non-destructively migrated from v1)
- **Engine:** SQLite (managed via `sqflite` in `lib/database/database_helper.dart`)
- **Storage Policy:** 100% local on-device storage. The database is lazily initialized and **never dropped or overwritten on application startup**, ensuring all user financial records and AI chat history persist across restarts and upgrades.

---

## Schema Specification

### 1. `transactions`

Stores all recorded income and expense entries (shared by Dashboard, Transactions, Budgets, Analytics, and the AI Financial Assistant's `FinancialToolsService`).

| Column | SQLite Type | Constraints | Description |
|---|---|---|---|
| `id` | `INTEGER` | `PRIMARY KEY AUTOINCREMENT` | Unique transaction identifier |
| `title` | `TEXT` | `NOT NULL` | Transaction title/description |
| `amount` | `REAL` | `NOT NULL` | Positive monetary amount (`> 0` validated at model & repository layers) |
| `type` | `TEXT` | `NOT NULL` | `'expense'` or `'income'` |
| `category` | `TEXT` | `NOT NULL` | Category name (e.g., `Food & Groceries`, `Salary`) |
| `date` | `TEXT` | `NOT NULL` | ISO-8601 date string |
| `note` | `TEXT` | Nullable | Optional user description/note |
| `created_at` | `TEXT` | Nullable | ISO-8601 creation timestamp |

**Indexes:** `idx_transactions_date`, `idx_transactions_type`, `idx_transactions_category`

---

### 2. `categories`

Stores both seeded default categories (10 Expense, 5 Income) and user-created custom categories.

| Column | SQLite Type | Constraints | Description |
|---|---|---|---|
| `id` | `INTEGER` | `PRIMARY KEY AUTOINCREMENT` | Unique category identifier |
| `name` | `TEXT` | `NOT NULL` | Display name of the category |
| `type` | `TEXT` | `NOT NULL` | `'expense'` or `'income'` |
| `icon` | `TEXT` | Nullable | Material icon key mapped in `AppConstants` |
| `is_default` | `INTEGER` | `DEFAULT 0` | `1` for seeded defaults, `0` for custom user categories |

---

### 3. `budgets`

Stores monthly overall spending limits and category-specific limits.

| Column | SQLite Type | Constraints | Description |
|---|---|---|---|
| `id` | `INTEGER` | `PRIMARY KEY AUTOINCREMENT` | Unique budget identifier |
| `category` | `TEXT` | Nullable | Category name, or `NULL` for an **Overall Monthly Budget** |
| `amount` | `REAL` | `NOT NULL` | Monthly spending limit (`> 0`) |
| `month` | `TEXT` | `NOT NULL` | Target month in `YYYY-MM` format (e.g., `2026-11`) |
| `created_at` | `TEXT` | Nullable | ISO-8601 creation timestamp |

**Indexes:** `idx_budgets_month`

---

### 4. `chat_messages` *(Added in Database Version 2)*

Stores chronological local conversation history for the AI Financial Assistant, including transaction confirmation proposal states.

| Column | SQLite Type | Constraints | Description |
|---|---|---|---|
| `id` | `INTEGER` | `PRIMARY KEY AUTOINCREMENT` | Unique message identifier |
| `sender` | `TEXT` | `NOT NULL` | `'user'` or `'assistant'` |
| `content` | `TEXT` | `NOT NULL` | Message display text |
| `timestamp` | `TEXT` | `NOT NULL` | ISO-8601 message timestamp |
| `intent` | `TEXT` | Nullable | Classified intent identifier (e.g., `monthlyExpenses`, `logTransaction`) |
| `pending_transaction_json` | `TEXT` | Nullable | Serialized JSON for `PendingTransactionProposal` (`pending` / `confirmed` / `cancelled`) |

**Indexes:** `idx_chat_messages_timestamp` on `chat_messages(timestamp)`

---

## Migration History (`onUpgrade`)

- **v1 → v2:** Executes `CREATE TABLE IF NOT EXISTS chat_messages (...)` and `CREATE INDEX IF NOT EXISTS idx_chat_messages_timestamp ...` inside a single atomic SQLite transaction. All pre-existing rows in `transactions`, `categories`, and `budgets` remain completely untouched (verified by automated migration tests).

---

## Security, Safety & Reset Behavior

- **No Arbitrary SQL:** The AI chatbot never generates or executes raw SQL. It exclusively invokes typed, read-only methods in `FinancialToolsService` backed by parameterized repository queries (`?` placeholders).
- **Explicit Write Confirmation:** Natural-language transaction descriptions only create a `PendingTransactionProposal` in memory/chat history; writes to `transactions` occur **only** after the user taps **Confirm Transaction** and model validation passes.
- **Clear Conversation vs Clear All Data:**
  - `DatabaseHelper.clearChatMessages()` deletes **only** `chat_messages`, leaving `transactions`, `budgets`, and `categories` untouched.
  - `DatabaseHelper.clearAllUserData()` atomically deletes `transactions`, `budgets`, `chat_messages`, and custom categories (`is_default = 0`), while preserving all 15 default categories.
