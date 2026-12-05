import '../database/database_helper.dart';
import '../models/chat_message_model.dart';

/// Data access repository for locally persisted AI Financial Assistant chat history.
class ChatRepository {
  ChatRepository({DatabaseHelper? databaseHelper})
      : _dbHelper = databaseHelper ?? DatabaseHelper.instance;

  final DatabaseHelper _dbHelper;

  Future<List<ChatMessageModel>> getAllMessages() async {
    final rows = await _dbHelper.query(
      DatabaseHelper.tableChatMessages,
      orderBy: 'timestamp ASC, id ASC',
    );
    return rows.map(ChatMessageModel.fromMap).toList();
  }

  Future<ChatMessageModel> insertMessage(ChatMessageModel message) async {
    final map = message.toMap()..remove('id');
    final id = await _dbHelper.insert(DatabaseHelper.tableChatMessages, map);
    return message.copyWith(id: id);
  }

  Future<int> updateMessage(ChatMessageModel message) async {
    if (message.id == null) {
      throw ArgumentError('Cannot update a chat message without an ID.');
    }
    final map = message.toMap()..remove('id');
    return _dbHelper.update(
      DatabaseHelper.tableChatMessages,
      map,
      where: 'id = ?',
      whereArgs: [message.id],
    );
  }

  Future<void> clearHistory() async {
    await _dbHelper.clearChatMessages();
  }
}
