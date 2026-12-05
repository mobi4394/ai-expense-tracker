import '../database/database_helper.dart';
import '../models/category_model.dart';

/// Data access repository for expense and income categories.
class CategoryRepository {
  CategoryRepository({DatabaseHelper? databaseHelper})
      : _dbHelper = databaseHelper ?? DatabaseHelper.instance;

  final DatabaseHelper _dbHelper;

  Future<List<CategoryModel>> getAllCategories() async {
    final rows = await _dbHelper.query(
      DatabaseHelper.tableCategories,
      orderBy: 'is_default DESC, id ASC',
    );
    return rows.map(CategoryModel.fromMap).toList();
  }

  Future<List<CategoryModel>> getCategoriesByType(String type) async {
    final rows = await _dbHelper.query(
      DatabaseHelper.tableCategories,
      where: 'type = ?',
      whereArgs: [type],
      orderBy: 'is_default DESC, id ASC',
    );
    return rows.map(CategoryModel.fromMap).toList();
  }

  Future<CategoryModel> insertCategory(CategoryModel category) async {
    final trimmedName = category.name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Category name cannot be empty.');
    }

    // Prevent duplicate category names within the same transaction type.
    final existing = await _dbHelper.query(
      DatabaseHelper.tableCategories,
      where: 'LOWER(name) = LOWER(?) AND type = ?',
      whereArgs: [trimmedName, category.type],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return CategoryModel.fromMap(existing.first);
    }

    final map = category.copyWith(name: trimmedName).toMap()..remove('id');
    final id = await _dbHelper.insert(DatabaseHelper.tableCategories, map);
    return category.copyWith(id: id, name: trimmedName);
  }

  Future<int> deleteCustomCategory(int id) async {
    return _dbHelper.delete(
      DatabaseHelper.tableCategories,
      where: 'id = ? AND is_default = 0',
      whereArgs: [id],
    );
  }
}
