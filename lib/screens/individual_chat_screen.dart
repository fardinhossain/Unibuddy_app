import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'dart:typed_data';
import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
// Using raw permission strings for compatibility with server rules
import 'package:file_selector/file_selector.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/gestures.dart';
import '../services/chat_deletion_service.dart';

// Updated Message model to handle different content types and status
class Message {
  final String content;
  final String senderId;
  final String type; // 'text', 'image', or 'file'
  final String? fileName;
  final String? fileId;
  final DateTime createdAt;
  String status; // 'sent', 'delivered', 'seen'
  List<String> deliveredTo; // List of user IDs who received the message
  List<String> seenBy; // List of user IDs who have seen the message
  final String? messageId; // Unique message ID from database

  Message({
    required this.content,
    required this.senderId,
    required this.type,
    this.fileName,
    this.fileId,
    required this.createdAt,
    this.status = 'sent',
    this.deliveredTo = const [],
    this.seenBy = const [],
    this.messageId,
  });

  factory Message.fromMap(Map<String, dynamic> map) {
    return Message(
      content: map['content'] ?? '',
      senderId: map['senderId'] ?? '',
      type: map['type'] ?? 'text',
      fileName: map['fileName'],
      fileId: map['fileId'],
      createdAt: DateTime.parse(map['\$createdAt'] ?? DateTime.now().toIso8601String()),
      status: map['status'] ?? 'sent',
      deliveredTo: List<String>.from(map['deliveredTo'] ?? []),
      seenBy: List<String>.from(map['seenBy'] ?? []),
      messageId: map['\$id'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'content': content,
      'senderId': senderId,
      'type': type,
      'fileName': fileName,
      'fileId': fileId,
      'status': status,
      'deliveredTo': deliveredTo,
      'seenBy': seenBy,
    };
  }
}

class IndividualChatScreen extends StatefulWidget {
  final Client client;
  final String conversationId;
  final String chatName;

  const IndividualChatScreen({
    Key? key,
    required this.client,
    required this.conversationId,
    required this.chatName,
  }) : super(key: key);

  @override
  _IndividualChatScreenState createState() => _IndividualChatScreenState();
}

class _IndividualChatScreenState extends State<IndividualChatScreen> {
  late final Databases databases;
  late final Account account;
  late final Realtime realtime;
  late final Storage storage; // Add Storage service
  String? _currentUserId;
  List<String> _participants = const [];

  final TextEditingController _messageController = TextEditingController();
  List<Message> _messages = [];
  bool _isLoading = true;
  StreamSubscription? _subscription;
  final Map<String, Uint8List> _imageCache = {};
  final Map<String, DateTime> _recentSentKeys = {}; // for deduping optimistic vs realtime

  // --- Appwrite Details ---
  final String databaseId = '68aa187c00265475d0d5';
  final String messagesCollectionId = '68acc03b0009a386008c';
  final String conversationsCollectionId = '68acbfb5002d830b765a';
  final String bucketId = '68acd9fb0000960970f2'; // Add your bucket ID
  final String projectId = '6894b8fe000da610eca2'; // Add your project ID

  @override
  void initState() {
    super.initState();
    databases = Databases(widget.client);
    account = Account(widget.client);
    realtime = Realtime(widget.client);
    storage = Storage(widget.client); // Initialize Storage
    _loadInitialMessages();
    _markConversationAsRead(); // Mark as read when opening chat
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _markConversationAsRead() async {
    try {
      if (_currentUserId == null) return;
      
      final prefs = await SharedPreferences.getInstance();
      
      // Update last seen time to current time
      final lastSeenJson = prefs.getString('last_seen_times_${_currentUserId}') ?? '{}';
      Map<String, dynamic> lastSeenMap;
      try {
        lastSeenMap = json.decode(lastSeenJson);
      } catch (e) {
        lastSeenMap = {};
      }
      
      lastSeenMap[widget.conversationId] = DateTime.now().millisecondsSinceEpoch;
      await prefs.setString('last_seen_times_${_currentUserId}', json.encode(lastSeenMap));
      
      // Mark recent messages as seen (temporarily disabled)
      // await _markRecentMessagesAsSeen();
      
    } catch (e) {
      print('Error marking conversation as read: $e');
    }
  }

  Future<void> _loadInitialMessages() async {
    try {
      final user = await account.get();
      _currentUserId = user.$id;

      // Load conversation participants for permissions - try multiple approaches
      try {
        final conv = await databases.getDocument(
          databaseId: databaseId,
          collectionId: conversationsCollectionId,
          documentId: widget.conversationId,
        );
        final parts = List<String>.from(conv.data['participants'] ?? const []);
        _participants = parts;
        print('📋 Conversation participants: $_participants');
      } catch (e) {
        print('❌ Failed to load conversation participants: $e');
        // Fallback: try to get participants from existing messages
        try {
          final msgResult = await databases.listDocuments(
            databaseId: databaseId,
            collectionId: messagesCollectionId,
            queries: [
              Query.equal('conversationId', widget.conversationId),
              Query.limit(50),
            ],
          );
          final senderIds = msgResult.documents
              .map((doc) => doc.data['senderId'] as String?)
              .where((id) => id != null)
              .cast<String>()
              .toSet()
              .toList();
          if (senderIds.isNotEmpty) {
            _participants = senderIds;
            print('📋 Participants from messages: $_participants');
          } else {
            _participants = _currentUserId != null ? <String>[_currentUserId!] : const [];
          }
        } catch (e2) {
          print('❌ Fallback participant detection also failed: $e2');
          _participants = _currentUserId != null ? <String>[_currentUserId!] : const [];
        }
      }

      // Load messages with fallback query strategy
      List<models.Document> messageDocuments = [];
      try {
        final result = await databases.listDocuments(
          databaseId: databaseId,
          collectionId: messagesCollectionId,
          queries: [
            Query.equal('conversationId', widget.conversationId),
            Query.orderAsc('\$createdAt'),
          ],
        );
        messageDocuments = result.documents;
      } catch (e) {
        print('Primary message query failed: $e');
        // Fallback: try broader query and filter client-side
        try {
          final result = await databases.listDocuments(
            databaseId: databaseId,
            collectionId: messagesCollectionId,
            queries: [Query.orderAsc('\$createdAt'), Query.limit(1000)],
          );
          messageDocuments = result.documents.where((doc) {
            return doc.data['conversationId'] == widget.conversationId;
          }).toList();
        } catch (e2) {
          print('Fallback message query failed: $e2');
        }
      }

      if (mounted) {
        // Filter messages based on deletion timestamp
        List<Message> filteredMessages = [];
        for (var doc in messageDocuments) {
          final message = Message.fromMap({
            ...doc.data,
            'messageId': doc.$id, // Include the document ID as messageId
          });
          // Check if this message should be shown based on deletion timestamp
          if (_currentUserId != null) {
            final shouldShow = await ChatDeletionService.shouldShowMessage(
              _currentUserId!, 
              widget.conversationId, 
              message.createdAt
            );
            if (shouldShow) {
              filteredMessages.add(message);
            }
          } else {
            filteredMessages.add(message);
          }
        }
        
        setState(() {
          _messages = filteredMessages;
          _isLoading = false;
        });
        // Debug: Show how many messages were loaded
        print('Loaded ${_messages.length} messages for conversation ${widget.conversationId} (filtered from ${messageDocuments.length})');
        
        // Mark recent messages as seen after loading
        _markRecentMessagesAsSeen();
      }

      _subscribeToMessages();
    } catch (e) {
      print(e);
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // Ensure we know all participants before sending the first message
  Future<List<String>> _ensureParticipants() async {
    if (_participants.isNotEmpty && _participants.length >= 2) return _participants;
    try {
      final conv = await databases.getDocument(
        databaseId: databaseId,
        collectionId: conversationsCollectionId,
        documentId: widget.conversationId,
      );
      final parts = List<String>.from(conv.data['participants'] ?? const []);
      if (parts.isNotEmpty) {
        _participants = parts;
      }
    } catch (_) {}
    if (_participants.isEmpty && _currentUserId != null) {
      _participants = <String>[_currentUserId!];
    }
    return _participants;
  }

  // Mark recent messages from other users as seen
  Future<void> _markRecentMessagesAsSeen() async {
    if (_currentUserId == null) return;
    
    try {
      // Get messages from other users that haven't been seen by current user
      final unreadMessages = _messages.where((msg) => 
        msg.senderId != _currentUserId! && 
        !msg.seenBy.contains(_currentUserId!)
      ).toList();
      
      for (final message in unreadMessages) {
        if (message.messageId != null) {
          final updatedSeenBy = [...message.seenBy, _currentUserId!];
          
          try {
            // Try to update database without status field
            await databases.updateDocument(
              databaseId: databaseId,
              collectionId: messagesCollectionId,
              documentId: message.messageId!,
              data: {
                'seenBy': updatedSeenBy,
                // Don't include status field as it's not in schema
              },
            );
            
            // Update local message
            if (mounted) {
              setState(() {
                final index = _messages.indexWhere((m) => m.messageId == message.messageId);
                if (index != -1) {
                  _messages[index].seenBy = updatedSeenBy;
                  _messages[index].status = 'seen'; // Update locally
                }
              });
            }
          } catch (e) {
            print('Error marking message ${message.messageId} as seen: $e');
            // If database update fails, at least update locally
            if (mounted) {
              setState(() {
                final index = _messages.indexWhere((m) => m.messageId == message.messageId);
                if (index != -1) {
                  _messages[index].seenBy = updatedSeenBy;
                  _messages[index].status = 'seen'; // Update locally
                }
              });
            }
          }
        }
      }
      
      print('✅ Marked ${unreadMessages.length} messages as seen');
    } catch (e) {
      print('Error in _markRecentMessagesAsSeen: $e');
    }
  }

  // Mark a single message as seen
  Future<void> _markMessageAsSeen(Message message) async {
    if (_currentUserId == null || message.messageId == null) return;
    if (message.seenBy.contains(_currentUserId!)) return; // Already seen
    
    try {
      // Try to add seenBy field - if it fails, we'll track seen status locally
      final updatedSeenBy = [...message.seenBy, _currentUserId!];
      
      try {
        await databases.updateDocument(
          databaseId: databaseId,
          collectionId: messagesCollectionId,
          documentId: message.messageId!,
          data: {
            'seenBy': updatedSeenBy,
            // Don't include status field as it's not in schema
          },
        );
        
        // Update local message
        if (mounted) {
          setState(() {
            final index = _messages.indexWhere((m) => m.messageId == message.messageId);
            if (index != -1) {
              _messages[index].seenBy = updatedSeenBy;
              _messages[index].status = 'seen'; // Update locally
            }
          });
        }
        
        print('✅ Marked message ${message.messageId} as seen');
      } catch (dbError) {
        print('Database update failed, tracking seen status locally: $dbError');
        // If database update fails, at least update locally
        if (mounted) {
          setState(() {
            final index = _messages.indexWhere((m) => m.messageId == message.messageId);
            if (index != -1) {
              _messages[index].seenBy = updatedSeenBy;
              _messages[index].status = 'seen'; // Update locally
            }
          });
        }
      }
    } catch (e) {
      print('Error marking message as seen: $e');
    }
  }

  void _subscribeToMessages() {
    final subscription = realtime.subscribe(['databases.$databaseId.collections.$messagesCollectionId.documents']);
    _subscription = subscription.stream.listen((response) async {
      if (response.events.contains('databases.*.collections.*.documents.*.create')) {
        final payload = response.payload;
        if (payload['conversationId'] == widget.conversationId) {
          // Deduplicate: if we just sent the same message optimistically, skip adding on realtime
          final senderId = payload['senderId'] as String?;
          final type = payload['type'] as String? ?? 'text';
          final content = payload['content'] as String? ?? '';
          final fileId = payload['fileId'] as String?;
          final key = _makeMsgKey(senderId ?? '', type, content, fileId);
          final now = DateTime.now();
          _pruneRecent(now);
          final recent = _recentSentKeys[key];
          if (senderId == _currentUserId && recent != null && now.difference(recent).inSeconds <= 5) {
            // Skip duplicate add; keep the optimistic bubble already shown
            _recentSentKeys.remove(key);
            
            // Update the optimistic message with real status
            final messageIndex = _messages.indexWhere((m) => 
              m.senderId == senderId && 
              m.content == content && 
              m.type == type &&
              m.status == 'sending'
            );
            if (messageIndex != -1) {
              setState(() {
                _messages[messageIndex].status = 'sent'; // Mark as sent when received from server
              });
            }
          } else {
            final newMessage = Message.fromMap({
              ...payload,
              'messageId': payload['\$id'], // Include the document ID as messageId
            });
            print('Realtime: Received new message from ${newMessage.senderId}'); // Debug
            
            // Check if this message should be shown based on deletion timestamp
            bool shouldShow = true;
            if (_currentUserId != null) {
              shouldShow = await ChatDeletionService.shouldShowMessage(
                _currentUserId!, 
                widget.conversationId, 
                newMessage.createdAt
              );
            }
            
            if (shouldShow && mounted) {
              setState(() {
                _messages.add(newMessage);
              });
              
              // Automatically mark incoming messages as seen
              if (newMessage.senderId != _currentUserId) {
                _markMessageAsSeen(newMessage);
              }
            }
          }
        }
      } else if (response.events.contains('databases.*.collections.*.documents.*.update')) {
        // Handle message status updates
        final payload = response.payload;
        if (payload['conversationId'] == widget.conversationId) {
          final messageId = payload['\$id'];
          final newStatus = payload['status'];
          
          if (messageId != null && newStatus != null) {
            final messageIndex = _messages.indexWhere((m) => m.messageId == messageId);
            if (messageIndex != -1 && mounted) {
              setState(() {
                _messages[messageIndex].status = newStatus;
                _messages[messageIndex].deliveredTo = List<String>.from(payload['deliveredTo'] ?? []);
                _messages[messageIndex].seenBy = List<String>.from(payload['seenBy'] ?? []);
              });
            }
          }
        }
      }
    });
  }

  Future<void> _sendMessage({
    required String content,
    required String type,
    String? fileName,
    String? fileId,
  }) async {
    if (content.isEmpty || _currentUserId == null) return;

    // Optimistically update the UI for text messages
    if (type == 'text') {
      // Track for dedupe before optimistic add
      final key = _makeMsgKey(_currentUserId!, type, content, fileId);
      _recentSentKeys[key] = DateTime.now();
      setState(() {
        _messages.add(Message(
          content: content,
          senderId: _currentUserId!,
          type: type,
          createdAt: DateTime.now(),
          status: 'sending', // Initial status
        ));
      });
    }

    try {
      // Make sure we include both ends in read permissions
      final parts = await _ensureParticipants();
      final data = {
        'conversationId': widget.conversationId,
        'senderId': _currentUserId,
        'type': type,
        'content': content,
        'fileName': fileName,
        'fileId': fileId,
        // Remove status tracking fields to avoid database schema conflicts
        // 'status': 'sent',
        // 'seenBy': <String>[], // Empty array for seen tracking
      };
      
      print('📤 Sending message from ${_currentUserId} to conversation ${widget.conversationId}');
      print('👥 Known participants: $_participants');
      
      // Simple permission strategy: ensure all participants can read
    final attempts = <List<String>>[
        [
          // Give explicit read to all participants, write to sender
      ...parts.toSet().map((uid) => 'read("user:$uid")'),
          'write("user:${_currentUserId}")',
          'update("user:${_currentUserId}")',
          'delete("user:${_currentUserId}")',
        ],
        [
          // Fallback: any authenticated user can read, sender controls
          'read("users")',
          'write("user:${_currentUserId}")',
          'update("user:${_currentUserId}")',
          'delete("user:${_currentUserId}")',
        ],
        [
          // Last resort: anyone can read (public read)
          'read("any")',
          'write("user:${_currentUserId}")',
          'update("user:${_currentUserId}")',
          'delete("user:${_currentUserId}")',
        ],
      ];
      
      AppwriteException? lastErr;
      for (final perms in attempts) {
        try {
          await databases.createDocument(
            databaseId: databaseId,
            collectionId: messagesCollectionId,
            documentId: ID.unique(),
            data: data,
            permissions: perms,
          );
          print('✅ Message created successfully with permissions: $perms');
          print('✅ Message data: $data');
          
          // Update optimistic message status to sent
          if (type == 'text') {
            final messageIndex = _messages.lastIndexWhere((m) => 
              m.senderId == _currentUserId && 
              m.content == content && 
              m.type == type &&
              m.status == 'sending'
            );
            if (messageIndex != -1 && mounted) {
              setState(() {
                _messages[messageIndex].status = 'sent';
              });
            }
          }
          
          lastErr = null;
          break;
        } on AppwriteException catch (e) {
          print('❌ Message creation failed with permissions $perms: ${e.message}');
          lastErr = e;
        }
      }
      if (lastErr != null) {
        print('🚨 All message creation attempts failed. Last error: ${lastErr.message}');
        
        // Update optimistic message to show failed status
        if (type == 'text') {
          final messageIndex = _messages.lastIndexWhere((m) => 
            m.senderId == _currentUserId && 
            m.content == content && 
            m.type == type &&
            m.status == 'sending'
          );
          if (messageIndex != -1 && mounted) {
            setState(() {
              _messages[messageIndex].status = 'failed';
            });
          }
        }
        
        // Show error to user
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to send message: ${lastErr.message}'),
              backgroundColor: Colors.red,
              action: SnackBarAction(
                label: 'Retry',
                textColor: Colors.white,
                onPressed: () => _sendMessage(
                  content: content,
                  type: type,
                  fileName: fileName,
                  fileId: fileId,
                ),
              ),
            ),
          );
        }
        
        throw lastErr;
      }
    } on AppwriteException catch (e) {
      print('🚨 Message sending error: ${e.message}');
      
      // Update optimistic message to show failed status
      if (type == 'text') {
        final messageIndex = _messages.lastIndexWhere((m) => 
          m.senderId == _currentUserId && 
          m.content == content && 
          m.type == type &&
          m.status == 'sending'
        );
        if (messageIndex != -1 && mounted) {
          setState(() {
            _messages[messageIndex].status = 'failed';
          });
        }
      }
      
      // Show error to user
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error sending message: ${e.message}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  String _makeMsgKey(String senderId, String type, String content, String? fileId) {
    final trimmed = content.trim();
    return '$senderId|$type|$trimmed|${fileId ?? ''}|${widget.conversationId}';
  }

  void _pruneRecent(DateTime now) {
    if (_recentSentKeys.length < 50) return;
    final cutoff = now.subtract(const Duration(seconds: 10));
    _recentSentKeys.removeWhere((_, ts) => ts.isBefore(cutoff));
  }

  Future<void> _pickAndUploadFile() async {
    try {
      // Show loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 20),
              Text('Uploading file...'),
            ],
          ),
        ),
      );

  final typeGroup = const XTypeGroup(label: 'files');
  final xFile = await openFile(acceptedTypeGroups: [typeGroup]);
  if (xFile == null) {
        Navigator.of(context).pop(); // Close loading dialog
        return;
      }
  final file = xFile;
      
  if (file.path.isEmpty) {
        Navigator.of(context).pop(); // Close loading dialog
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not access the selected file')),
          );
        }
        return;
      }

      // Check file size (limit to 10MB)
      final fileSize = await file.length();
      if (fileSize > 10 * 1024 * 1024) {
        Navigator.of(context).pop(); // Close loading dialog
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('File size must be less than 10MB')),
          );
        }
        return;
      }
      
    // Upload file with simplified permission strategy  
    final parts = await _ensureParticipants();
    final uploadAttempts = <List<String>>[
        [
          // Give explicit read to all participants, write to uploader
      ...parts.toSet().map((uid) => 'read("user:$uid")'),
          'write("user:${_currentUserId}")',
          'update("user:${_currentUserId}")',
          'delete("user:${_currentUserId}")',
        ],
        [
          // Fallback: any authenticated user can read, uploader controls
          'read("users")',
          'write("user:${_currentUserId}")',
          'update("user:${_currentUserId}")',
          'delete("user:${_currentUserId}")',
        ],
        [
          // Last resort: anyone can read (public read)
          'read("any")',
          'write("user:${_currentUserId}")',
          'update("user:${_currentUserId}")',
          'delete("user:${_currentUserId}")',
        ],
      ];

      models.File? uploadedFile;
      AppwriteException? lastUploadErr;
      for (final perms in uploadAttempts) {
        try {
          uploadedFile = await storage.createFile(
            bucketId: bucketId,
            fileId: ID.unique(),
            file: InputFile.fromPath(path: file.path, filename: p.basename(file.path)),
            permissions: perms,
          );
          lastUploadErr = null;
          break;
        } on AppwriteException catch (e) {
          lastUploadErr = e;
        }
      }
  if (uploadedFile == null) throw lastUploadErr ?? Exception('Upload failed');

      final ext = p.extension(file.path).replaceFirst('.', '').toLowerCase();
      final fileType = ['jpg', 'jpeg', 'png', 'gif', 'webp'].contains(ext)
          ? 'image'
          : 'file';

      Navigator.of(context).pop(); // Close loading dialog

      // Send a message to the database with the file info
      await _sendMessage(
        content: p.basename(file.path), // Use filename as content for file messages
        type: fileType,
        fileName: p.basename(file.path),
        fileId: uploadedFile.$id,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${fileType == 'image' ? 'Image' : 'File'} uploaded successfully')),
        );
      }
    } on AppwriteException catch (e) {
      Navigator.of(context).pop(); // Close loading dialog
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error uploading file: ${e.message}')),
        );
      }
    } catch (e) {
      Navigator.of(context).pop(); // Close loading dialog
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error selecting file: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(widget.chatName),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 1,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16.0),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final message = _messages[index];
                      final isMe = message.senderId == _currentUserId;
                      return Dismissible(
                        key: ValueKey('msg-${message.senderId}-${message.type}-${message.fileId ?? ''}-${message.content.hashCode}-$index'),
                        direction: isMe ? DismissDirection.endToStart : DismissDirection.none,
                        background: Container(
                          alignment: Alignment.centerRight,
                          color: Colors.red.shade400,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: const Icon(Icons.delete, color: Colors.white),
                        ),
                        confirmDismiss: isMe
                            ? (_) async => await showDialog<bool>(
                                      context: context,
                                      builder: (context) => AlertDialog(
                                        title: const Text('Delete message?'),
                                        content: const Text('This removes the message for you.'),
                                        actions: [
                                          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                                          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
                                        ],
                                      ),
                                    ) ??
                                    false
                            : null,
                        onDismissed: (_) => _deleteMessage(message),
                        child: _buildMessageBubble(message, isMe),
                      );
                    },
                  ),
                ),
                _buildMessageComposer(),
              ],
            ),
    );
  }

  Widget _buildMessageBubble(Message message, bool isMe) {
    Widget messageContent;
    switch (message.type) {
      case 'image':
        messageContent = FutureBuilder<Uint8List?>(
          future: _loadImageBytes(message.fileId!),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const SizedBox(width: 140, height: 140, child: Center(child: CircularProgressIndicator()));
            }
            final bytes = snap.data;
            if (bytes == null) {
              return Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.broken_image, color: Colors.grey),
                    SizedBox(width: 8),
                    Text('Failed to load image'),
                  ],
                ),
              );
            }
            return GestureDetector(
              onTap: () => _showFullScreenImage(bytes, message.fileName ?? 'Image'),
              child: Hero(
                tag: 'chat_image_${bytes.hashCode}',
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(bytes, fit: BoxFit.cover),
                ),
              ),
            );
          },
        );
        break;
      case 'file':
        messageContent = InkWell(
          onTap: () async {
            try {
              final result = await storage.getFileDownload(
                bucketId: bucketId,
                fileId: message.fileId!,
              );
              final directory = await getApplicationDocumentsDirectory();
              final file = File('${directory.path}/${message.fileName}');
              await file.writeAsBytes(result);
              OpenFile.open(file.path);
            } catch (e) {
              print(e);
            }
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.insert_drive_file, color: isMe ? Colors.white : Colors.black54),
              const SizedBox(width: 8),
              Flexible(child: Text(message.fileName ?? 'File', style: TextStyle(color: isMe ? Colors.white : Colors.black87))),
            ],
          ),
        );
        break;
      default: // 'text'
        messageContent = _buildLinkifiedText(message.content, isMe);
    }

    return Row(
      mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        Flexible(
          child: Column(
            crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 4.0),
                padding: const EdgeInsets.all(8.0),
                constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.7),
                decoration: BoxDecoration(
                  color: isMe ? Colors.green : Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: messageContent,
              ),
              if (isMe) _buildMessageStatusIndicator(message),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMessageStatusIndicator(Message message) {
    Widget statusIcon;
    Color iconColor = Colors.grey;

    // Determine the actual status based on seenBy array and current status
    String actualStatus = message.status;
    
    // If the message has been seen by other users (not the sender), mark as seen
    if (message.seenBy.isNotEmpty && message.senderId == _currentUserId) {
      // Check if anyone other than the sender has seen it
      final otherViewers = message.seenBy.where((userId) => userId != _currentUserId).toList();
      if (otherViewers.isNotEmpty) {
        actualStatus = 'seen';
      }
    }

    switch (actualStatus) {
      case 'sending':
        statusIcon = const SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(strokeWidth: 1.5),
        );
        break;
      case 'failed':
        statusIcon = const Icon(Icons.error, size: 16);
        iconColor = Colors.red;
        break;
      case 'sent':
        statusIcon = const Icon(Icons.check, size: 16);
        iconColor = Colors.grey;
        break;
      case 'delivered':
        statusIcon = const Icon(Icons.done_all, size: 16);
        iconColor = Colors.grey;
        break;
      case 'seen':
        statusIcon = const Icon(Icons.done_all, size: 16);
        iconColor = Colors.blue; // Blue checkmarks for seen messages
        break;
      default:
        statusIcon = const Icon(Icons.access_time, size: 16);
        iconColor = Colors.grey;
    }

    return Padding(
      padding: const EdgeInsets.only(top: 2, right: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            DateFormat('HH:mm').format(message.createdAt),
            style: const TextStyle(
              fontSize: 11,
              color: Colors.grey,
            ),
          ),
          const SizedBox(width: 4),
          IconTheme(
            data: IconThemeData(color: iconColor),
            child: statusIcon,
          ),
        ],
      ),
    );
  }

  Future<Uint8List?> _loadImageBytes(String fileId) async {
    // Return from cache if present
    final cached = _imageCache[fileId];
    if (cached != null) return cached;
    try {
      final bytes = await storage.getFileView(
        bucketId: bucketId,
        fileId: fileId,
      );
      _imageCache[fileId] = bytes;
      return bytes;
    } on AppwriteException catch (e) {
      debugPrint('load chat image failed: ${e.code} ${e.message}');
      return null;
    }
  }

  void _showFullScreenImage(Uint8List imageBytes, String title) {
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => FullScreenChatImageViewer(
          imageBytes: imageBytes,
          title: title,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          const begin = 0.0;
          const end = 1.0;
          const curve = Curves.easeInOut;

          var scaleAnimation = Tween(begin: begin, end: end).animate(
            CurvedAnimation(parent: animation, curve: curve),
          );
          var fadeAnimation = Tween(begin: 0.0, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: curve),
          );

          return FadeTransition(
            opacity: fadeAnimation,
            child: ScaleTransition(
              scale: scaleAnimation,
              child: child,
            ),
          );
        },
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  Widget _buildMessageComposer() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Emoji',
            icon: const Icon(Icons.emoji_emotions_outlined, color: Colors.orangeAccent),
            onPressed: _showEmojiPicker,
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.add, color: Colors.green),
            onSelected: (value) {
              if (value == 'file') {
                _pickAndUploadFile();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'file',
                child: Row(
                  children: [
                    Icon(Icons.attach_file),
                    SizedBox(width: 8),
                    Text('Attach File'),
                  ],
                ),
              ),
            ],
          ),
          Expanded(
            child: TextField(
              controller: _messageController,
              decoration: InputDecoration(
                hintText: 'Type a message...',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20.0),
              ),
              onSubmitted: (text) {
                if (text.trim().isNotEmpty) {
                  _sendMessage(content: text.trim(), type: 'text');
                  _messageController.clear();
                }
              },
            ),
          ),
          IconButton(
            icon: const Icon(Icons.send, color: Colors.green),
            onPressed: () {
              if (_messageController.text.trim().isNotEmpty) {
                _sendMessage(content: _messageController.text.trim(), type: 'text');
                _messageController.clear();
              }
            },
          ),
        ],
      ),
    );
  }

  // Make links tappable and open via external apps
  Widget _buildLinkifiedText(String content, bool isMe) {
    final TextStyle base = TextStyle(color: isMe ? Colors.white : Colors.black87);
    final TextStyle link = base.copyWith(
      color: isMe ? Colors.yellowAccent : Colors.blue,
      decoration: TextDecoration.underline,
    );

    final urlRegex = RegExp(r'(https?:\/\/[^\s]+)');
    final spans = <TextSpan>[];
    int start = 0;
    for (final match in urlRegex.allMatches(content)) {
      if (match.start > start) {
        spans.add(TextSpan(text: content.substring(start, match.start), style: base));
      }
      final url = content.substring(match.start, match.end);
      spans.add(
        TextSpan(
          text: url,
          style: link,
          recognizer: (TapGestureRecognizer()..onTap = () async {
            final uri = Uri.tryParse(url);
            if (uri != null) {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            }
          }),
        ),
      );
      start = match.end;
    }
    if (start < content.length) {
      spans.add(TextSpan(text: content.substring(start), style: base));
    }
    return RichText(text: TextSpan(children: spans));
  }

  void _showEmojiPicker() {
    const emojis = ['😀','😁','😂','🤣','😊','😍','😎','🤔','🙌','👍','👌','🙏','🔥','🎉','💯','❤️','💖','✨','⭐','🥳'];
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 8,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: emojis.length,
            itemBuilder: (context, index) {
              final e = emojis[index];
              return InkWell(
                onTap: () {
                  final text = _messageController.text;
                  final sel = _messageController.selection;
                  final before = sel.start >= 0 ? text.substring(0, sel.start) : text;
                  final after = sel.end >= 0 && sel.end <= text.length ? text.substring(sel.end) : '';
                  final newText = before + e + after;
                  _messageController.text = newText;
                  _messageController.selection = TextSelection.collapsed(offset: (before + e).length);
                },
                child: Center(child: Text(e, style: const TextStyle(fontSize: 24))),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _deleteMessage(Message message) async {
    try {
      // Try to locate the message document by querying for a close match
      final res = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: messagesCollectionId,
        queries: [
          Query.equal('conversationId', widget.conversationId),
          Query.equal('senderId', message.senderId),
          Query.equal('type', message.type),
          // Content match could be large; still ok for our use case
          Query.equal('content', message.content),
        ],
      );
      if (res.documents.isNotEmpty) {
        final docId = res.documents.first.$id;
        await databases.deleteDocument(
          databaseId: databaseId,
          collectionId: messagesCollectionId,
          documentId: docId,
        );
      }
    } on AppwriteException catch (e) {
      debugPrint('delete msg failed: ${e.code} ${e.message}');
    } finally {
      if (mounted) {
        setState(() {
          _messages.removeWhere((m) =>
              m.senderId == message.senderId &&
              m.type == message.type &&
              m.content == message.content &&
              (m.fileId ?? '') == (message.fileId ?? ''));
        });
      }
    }
  }
}

class FullScreenChatImageViewer extends StatefulWidget {
  final Uint8List imageBytes;
  final String title;

  const FullScreenChatImageViewer({
    Key? key,
    required this.imageBytes,
    required this.title,
  }) : super(key: key);

  @override
  _FullScreenChatImageViewerState createState() => _FullScreenChatImageViewerState();
}

class _FullScreenChatImageViewerState extends State<FullScreenChatImageViewer> {
  bool _isAppBarVisible = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _isAppBarVisible ? AppBar(
        backgroundColor: Colors.black.withOpacity(0.7),
        foregroundColor: Colors.white,
        title: Text(widget.title),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: () {
              // TODO: Implement image sharing functionality
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Share functionality coming soon!')),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ) : null,
      body: GestureDetector(
        onTap: () {
          setState(() {
            _isAppBarVisible = !_isAppBarVisible;
          });
        },
        child: Container(
          width: double.infinity,
          height: double.infinity,
          child: InteractiveViewer(
            panEnabled: true,
            boundaryMargin: const EdgeInsets.all(20),
            minScale: 0.5,
            maxScale: 4.0,
            child: Center(
              child: Hero(
                tag: 'chat_image_${widget.imageBytes.hashCode}',
                child: Image.memory(
                  widget.imageBytes,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.broken_image,
                          size: 64,
                          color: Colors.grey.shade600,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Unable to load image',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}