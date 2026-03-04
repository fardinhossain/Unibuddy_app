import 'package:shared_preferences/shared_preferences.dart';

class ChatDeletionService {
  static const String _deletedConversationsKey = 'deleted_conversations_';
  static const String _messagesDeletionTimestampKey = 'deleted_messages_timestamp_';

  // Get the timestamp when a conversation was deleted
  static Future<DateTime?> getConversationDeletionTime(String userId, String conversationId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final timestamp = prefs.getInt('${_messagesDeletionTimestampKey}${userId}_$conversationId');
      if (timestamp != null) {
        return DateTime.fromMillisecondsSinceEpoch(timestamp);
      }
    } catch (e) {
      print('Error getting deletion time: $e');
    }
    return null;
  }

  // Mark a conversation as deleted and store the deletion timestamp
  static Future<void> markConversationAsDeleted(String userId, String conversationId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final deletionTime = DateTime.now().millisecondsSinceEpoch;
      await prefs.setInt('${_messagesDeletionTimestampKey}${userId}_$conversationId', deletionTime);
      
      // Also add to deleted conversations list
      final deletedList = prefs.getStringList('${_deletedConversationsKey}$userId') ?? [];
      if (!deletedList.contains(conversationId)) {
        deletedList.add(conversationId);
        await prefs.setStringList('${_deletedConversationsKey}$userId', deletedList);
      }
    } catch (e) {
      print('Error marking conversation as deleted: $e');
    }
  }

  // Restore a deleted conversation (remove from deleted list and clear deletion timestamp)
  static Future<void> restoreConversation(String userId, String conversationId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      // Remove from deleted conversations list
      final deletedList = prefs.getStringList('${_deletedConversationsKey}$userId') ?? [];
      deletedList.remove(conversationId);
      await prefs.setStringList('${_deletedConversationsKey}$userId', deletedList);
      
      // Remove the deletion timestamp (this allows old messages to be visible again)
      await prefs.remove('${_messagesDeletionTimestampKey}${userId}_$conversationId');
    } catch (e) {
      print('Error restoring conversation: $e');
    }
  }

  // Check if a conversation is currently deleted
  static Future<bool> isConversationDeleted(String userId, String conversationId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final deletedList = prefs.getStringList('${_deletedConversationsKey}$userId') ?? [];
      return deletedList.contains(conversationId);
    } catch (e) {
      print('Error checking if conversation is deleted: $e');
      return false;
    }
  }

  // Filter messages based on deletion timestamp
  // Returns true if the message should be shown (was sent after deletion or conversation was never deleted)
  static Future<bool> shouldShowMessage(String userId, String conversationId, DateTime messageTime) async {
    final deletionTime = await getConversationDeletionTime(userId, conversationId);
    if (deletionTime == null) {
      return true; // Never deleted, show all messages
    }
    return messageTime.isAfter(deletionTime); // Only show messages sent after deletion
  }
}
