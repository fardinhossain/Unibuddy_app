import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:typed_data';
import 'dart:convert';
import 'individual_chat_screen.dart';
import 'user_search_screen.dart';
import 'friends_screen.dart';
import '../services/chat_deletion_service.dart';

// A model to represent a conversation
class Conversation {
  final String documentId;
  final List<String> participants;
  final bool isGroup;
  String displayName; // This will be the other user's name or the group name
  String? avatarUrl; // Profile picture URL
  Uint8List? avatarBytes; // Profile picture bytes for file-based avatars
  int unreadCount; // Number of unread messages
  String? lastMessage; // Last message content
  DateTime? lastMessageTime; // Time of last message
  String? lastMessageSenderId; // ID of who sent the last message

  Conversation({
    required this.documentId,
    required this.participants,
    required this.isGroup,
    this.displayName = 'Loading...',
    this.avatarUrl,
    this.avatarBytes,
    this.unreadCount = 0,
    this.lastMessage,
    this.lastMessageTime,
    this.lastMessageSenderId,
  });
}

// A model to represent a user's public profile
class UserProfile {
  final String userId;
  final String username;
  final String email;
  final String? mainname; // Add mainname field

  UserProfile({
    required this.userId, 
    required this.username, 
    required this.email,
    this.mainname,
  });
}

class ChatListScreen extends StatefulWidget {
  final Client client;
  const ChatListScreen({Key? key, required this.client}) : super(key: key);

  @override
  _ChatListScreenState createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> with SingleTickerProviderStateMixin {
  late final Databases databases;
  late final Account account;
  late final Storage storage;
  late final Realtime realtime;
  late final Functions functions;
  late TabController _tabController;
  String? _currentUserId;
  bool _isLoading = true;
  List<Conversation> _conversations = [];
  List<Conversation> _hiddenConversations = [];
  Set<String> _deletedConversationIds = {};
  Set<String> _hiddenConversationIds = {};
  final Map<String, Uint8List> _avatarCache = {};
  final Map<String, DateTime> _lastSeenTimes = {}; // Track when user last viewed each conversation
  RealtimeSubscription? _messageSubscription;

  final String databaseId = '68aa187c00265475d0d5';
  final String profilesCollectionId = '68acd78d00297bc1b51a';
  final String conversationsCollectionId = '68acbfb5002d830b765a';
  final String messagesCollectionId = '68acc03b0009a386008c';
  final String bucketId = '68acd9fb0000960970f2'; // Same bucket as profile pictures
  // Optional: Appwrite Function to delete an entire conversation (messages + conversation)
  final String deleteConversationFunctionId = 'YOUR_DELETE_CONVERSATION_FUNCTION_ID';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    databases = Databases(widget.client);
    account = Account(widget.client);
    storage = Storage(widget.client);
    realtime = Realtime(widget.client);
    functions = Functions(widget.client);
    _initializeChat(); // Use lighter initialization
  }

  Future<void> _initializeChat() async {
    try {
      // Get current user first
      final user = await account.get();
      _currentUserId = user.$id;
      
      // Load hidden conversations quickly
      await _loadHiddenConversations();
      
      // Set loading to false immediately to show UI
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
      
      // Fetch conversations in background
      _fetchConversationsBackground();
    } catch (e) {
      print('Error initializing chat: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _messageSubscription?.close();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadHiddenConversations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hidden = prefs.getStringList('hidden_conversations_${_currentUserId ?? ''}') ?? [];
      final deleted = prefs.getStringList('deleted_conversations_${_currentUserId ?? ''}') ?? [];
      _hiddenConversationIds = hidden.toSet();
      _deletedConversationIds = deleted.toSet();
      
      // Load last seen times
      final lastSeenJson = prefs.getString('last_seen_times_${_currentUserId ?? ''}') ?? '{}';
      try {
        final Map<String, dynamic> lastSeenMap = json.decode(lastSeenJson);
        _lastSeenTimes.clear();
        for (final entry in lastSeenMap.entries) {
          _lastSeenTimes[entry.key] = DateTime.fromMillisecondsSinceEpoch(entry.value);
        }
      } catch (e) {
        print('Error parsing last seen times: $e');
      }
      
      debugPrint('Loaded ${_hiddenConversationIds.length} hidden and ${_deletedConversationIds.length} deleted conversations for user $_currentUserId');
    } catch (e) {
      print('Error loading hidden conversations: $e');
    }
  }

  Future<void> _loadAvatarBytes(String userId, String fileId, Conversation conversation) async {
    try {
      // Check cache first
      final cached = _avatarCache[fileId];
      if (cached != null) {
        if (mounted) {
          setState(() {
            conversation.avatarBytes = cached;
          });
        }
        return;
      }

      // Load in background to avoid blocking UI
      storage.getFileView(
        bucketId: bucketId,
        fileId: fileId,
      ).then((bytes) {
        // Cache the result
        _avatarCache[fileId] = bytes;
        
        if (mounted) {
          setState(() {
            conversation.avatarBytes = bytes;
            conversation.avatarUrl = null; // prefer bytes when available
          });
        }
      }).catchError((e) {
        print('loadAvatarBytes failed for user $userId: $e');
      });
    } catch (e) {
      print('loadAvatarBytes error for user $userId: $e');
    }
  }

  Future<void> _saveHiddenConversations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('hidden_conversations_${_currentUserId ?? ''}', _hiddenConversationIds.toList());
      await prefs.setStringList('deleted_conversations_${_currentUserId ?? ''}', _deletedConversationIds.toList());
      
      // Save last seen times
      final lastSeenMap = <String, int>{};
      for (final entry in _lastSeenTimes.entries) {
        lastSeenMap[entry.key] = entry.value.millisecondsSinceEpoch;
      }
      await prefs.setString('last_seen_times_${_currentUserId ?? ''}', json.encode(lastSeenMap));
    } catch (e) {
      print('Error saving hidden conversations: $e');
    }
  }

  void _setupMessageSubscription() {
    if (_currentUserId == null) return;
    
    try {
      _messageSubscription = realtime.subscribe([
        'databases.${databaseId}.collections.${messagesCollectionId}.documents'
      ]);
      
      _messageSubscription?.stream.listen((event) {
        if (event.events.contains('databases.*.collections.*.documents.*.create')) {
          final messageData = event.payload;
          final conversationId = messageData['conversationId'];
          final senderId = messageData['senderId'];
          final messageContent = messageData['content'] ?? '';
          final messageTime = DateTime.parse(messageData['\$createdAt'] ?? DateTime.now().toIso8601String());
          
          // Only process if the message is from another user
          if (senderId != _currentUserId) {
            _updateConversationWithNewMessage(conversationId, messageContent, messageTime, senderId);
            
            // If conversation was hidden, unhide it
            if (_hiddenConversationIds.contains(conversationId)) {
              _unhideConversation(conversationId);
            }
            
            // If conversation was deleted, restore it
            if (_deletedConversationIds.contains(conversationId)) {
              _restoreDeletedConversation(conversationId);
            }
          }
        }
      });
    } catch (e) {
      print('Error setting up message subscription: $e');
    }
  }

  void _updateConversationWithNewMessage(String conversationId, String content, DateTime time, String senderId) {
    if (!mounted) return;
    
    setState(() {
      // Update active conversations
      for (var conv in _conversations) {
        if (conv.documentId == conversationId) {
          conv.lastMessage = content;
          conv.lastMessageTime = time;
          conv.lastMessageSenderId = senderId;
          // Only increment unread if user hasn't seen this conversation recently
          final lastSeen = _lastSeenTimes[conversationId];
          if (lastSeen == null || time.isAfter(lastSeen)) {
            conv.unreadCount++;
          }
          break;
        }
      }
      
      // Update hidden conversations too
      for (var conv in _hiddenConversations) {
        if (conv.documentId == conversationId) {
          conv.lastMessage = content;
          conv.lastMessageTime = time;
          conv.lastMessageSenderId = senderId;
          final lastSeen = _lastSeenTimes[conversationId];
          if (lastSeen == null || time.isAfter(lastSeen)) {
            conv.unreadCount++;
          }
          break;
        }
      }
    });
  }

  Future<void> _unhideConversation(String conversationId) async {
    setState(() {
      _hiddenConversationIds.remove(conversationId);
    });
    await _saveHiddenConversations();
    _fetchConversationsBackground(); // Refresh in background
  }

  Future<void> _restoreDeletedConversation(String conversationId) async {
    // Restore the conversation using the service
    if (_currentUserId != null) {
      await ChatDeletionService.restoreConversation(_currentUserId!, conversationId);
    }
    
    setState(() {
      _deletedConversationIds.remove(conversationId);
    });
    await _saveHiddenConversations();
    _fetchConversationsBackground(); // Refresh in background
  }

  Future<void> _fetchConversationsBackground() async {
    // Fetch conversations without blocking UI
    try {
      await _fetchConversations();
    } catch (e) {
      print('Background fetch error: $e');
    }
  }

  Future<void> _fetchConversations() async {
    try {
      // Skip if user ID not set
      if (_currentUserId == null) return;

      // Quick query for conversations
      final result = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: conversationsCollectionId,
        queries: [
          Query.contains('participants', _currentUserId!),
          Query.limit(50), // Limit results for faster loading
        ],
      );

      List<Conversation> fetchedConversations = [];
      List<Conversation> hiddenConversations = [];
      
      // Process conversations in batches to avoid blocking UI
      for (int i = 0; i < result.documents.length; i += 5) {
        final batch = result.documents.skip(i).take(5);
        await _processBatch(batch.toList(), fetchedConversations, hiddenConversations);
        
        // Update UI after each batch
        if (mounted && i == 0) {
          setState(() {
            _conversations = [...fetchedConversations];
            _hiddenConversations = [...hiddenConversations];
          });
        }
      }

      if (mounted) {
        setState(() {
          _conversations = fetchedConversations;
          _hiddenConversations = hiddenConversations;
        });
      }
      
      // Setup realtime subscription after initial load
      _setupMessageSubscription();
    } on AppwriteException catch (e) {
      print('Conversation fetch error: ${e.message}');
    }
  }

  Future<void> _processBatch(
    List<models.Document> docs, 
    List<Conversation> fetchedConversations, 
    List<Conversation> hiddenConversations
  ) async {
    for (var doc in docs) {
      final participants = List<String>.from(doc.data['participants']);
      
      final conversation = Conversation(
        documentId: doc.$id,
        participants: participants,
        isGroup: doc.data['isGroup'] ?? false,
      );

      // Set basic display name quickly
      if (conversation.isGroup) {
        conversation.displayName = doc.data['groupName'] ?? 'Group Chat';
      } else {
        final otherUserId = participants.firstWhere((id) => id != _currentUserId, orElse: () => '');
        conversation.displayName = 'User'; // Temporary, will be updated
        
        // Load user profile in background
        _loadUserProfile(otherUserId, conversation);
      }
      
      // Load last message info quickly (without detailed processing)
      _loadLastMessageInfoQuick(conversation);
      
      // Categorize conversation
      if (_hiddenConversationIds.contains(doc.$id)) {
        hiddenConversations.add(conversation);
      } else if (!_deletedConversationIds.contains(doc.$id)) {
        fetchedConversations.add(conversation);
      }
    }
  }

  Future<void> _loadUserProfile(String userId, Conversation conversation) async {
    try {
      final profileDoc = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: profilesCollectionId,
        queries: [Query.equal('userId', userId)],
      );
      
      if (profileDoc.documents.isNotEmpty && mounted) {
        final profile = profileDoc.documents.first.data;
        
        String displayName = 'Unknown User';
        if (profile['mainname'] != null && profile['mainname'].toString().trim().isNotEmpty) {
          displayName = profile['mainname'];
        } else if (profile['username'] != null && profile['username'].toString().trim().isNotEmpty) {
          displayName = profile['username'];
        }
        
        setState(() {
          conversation.displayName = displayName;
        });
        
        // Load avatar in background if available
        final avatarUrl = profile['avatarUrl'];
        if (avatarUrl != null && avatarUrl is String && avatarUrl.isNotEmpty) {
          if (!avatarUrl.startsWith('http')) {
            _loadAvatarBytes(userId, avatarUrl, conversation);
          } else {
            conversation.avatarUrl = avatarUrl;
          }
        }
      }
    } catch (e) {
      print('Failed to fetch user profile for $userId: $e');
    }
  }

  Future<void> _loadLastMessageInfoQuick(Conversation conversation) async {
    try {
      final messagesResult = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: messagesCollectionId,
        queries: [
          Query.equal('conversationId', conversation.documentId),
          Query.orderDesc('\$createdAt'),
          Query.limit(1),
        ],
      );
      
      if (messagesResult.documents.isNotEmpty && mounted) {
        final lastMsg = messagesResult.documents.first;
        setState(() {
          conversation.lastMessage = lastMsg.data['content'] ?? '';
          conversation.lastMessageTime = DateTime.parse(lastMsg.data['\$createdAt']);
          conversation.lastMessageSenderId = lastMsg.data['senderId'];
        });
        
        // Calculate unread count in background
        _calculateUnreadCount(conversation);
      }
    } catch (e) {
      print('Error loading last message for ${conversation.documentId}: $e');
    }
  }

  Future<void> _calculateUnreadCount(Conversation conversation) async {
    try {
      final lastSeen = _lastSeenTimes[conversation.documentId];
      int unreadCount = 0;
      
      if (lastSeen != null) {
        final unreadResult = await databases.listDocuments(
          databaseId: databaseId,
          collectionId: messagesCollectionId,
          queries: [
            Query.equal('conversationId', conversation.documentId),
            Query.greaterThan('\$createdAt', lastSeen.toIso8601String()),
            Query.notEqual('senderId', _currentUserId ?? ''),
          ],
        );
        unreadCount = unreadResult.documents.length;
      } else {
        final unreadResult = await databases.listDocuments(
          databaseId: databaseId,
          collectionId: messagesCollectionId,
          queries: [
            Query.equal('conversationId', conversation.documentId),
            Query.notEqual('senderId', _currentUserId ?? ''),
            Query.limit(10), // Limit for performance
          ],
        );
        unreadCount = unreadResult.documents.length;
      }
      
      if (mounted && unreadCount != conversation.unreadCount) {
        setState(() {
          conversation.unreadCount = unreadCount;
        });
      }
    } catch (e) {
      print('Error calculating unread count: $e');
    }
  }

  Future<void> _showCreateGroupDialog() async {
    final groupNameController = TextEditingController();
    List<String> selectedUserIds = [];
    List<UserProfile> availableUsers = [];
    bool isLoading = true;
    
    return showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            // Fetch available users only once
            if (isLoading) {
              _fetchAvailableUsers().then((users) {
                setState(() {
                  availableUsers = users;
                  isLoading = false;
                });
              });
            }

            return AlertDialog(
              title: const Text("Create Group Chat"),
              content: SizedBox(
                width: double.maxFinite,
                height: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: groupNameController,
                      decoration: const InputDecoration(
                        labelText: 'Group Name',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.group),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Text("Select Members:", style: TextStyle(fontWeight: FontWeight.bold)),
                        const Spacer(),
                        Text("${selectedUserIds.length} selected", style: TextStyle(color: Colors.grey.shade600)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (isLoading)
                      const Expanded(child: Center(child: CircularProgressIndicator()))
                    else
                      Expanded(
                        child: ListView.builder(
                          itemCount: availableUsers.length,
                          itemBuilder: (context, index) {
                            final user = availableUsers[index];
                            final isSelected = selectedUserIds.contains(user.userId);
                            final displayName = user.mainname?.isNotEmpty == true 
                                ? user.mainname! 
                                : user.username;
                            return Card(
                              child: CheckboxListTile(
                                title: Text(displayName),
                                subtitle: Text(user.email),
                                secondary: CircleAvatar(
                                  backgroundColor: Colors.green.shade100,
                                  child: Text(
                                    displayName.substring(0, 1).toUpperCase(),
                                    style: TextStyle(color: Colors.green.shade700),
                                  ),
                                ),
                                value: isSelected,
                                onChanged: (bool? value) {
                                  setState(() {
                                    if (value == true) {
                                      selectedUserIds.add(user.userId);
                                    } else {
                                      selectedUserIds.remove(user.userId);
                                    }
                                  });
                                },
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text("Cancel"),
                ),
                ElevatedButton(
                  onPressed: selectedUserIds.length < 2 || groupNameController.text.trim().isEmpty
                      ? null
                      : () async {
                          await _createGroup(groupNameController.text.trim(), selectedUserIds);
                          Navigator.of(context).pop();
                        },
                  child: const Text("Create Group"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<List<UserProfile>> _fetchAvailableUsers() async {
    try {
      final result = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: profilesCollectionId,
      );
      
      return result.documents
          .map((doc) => UserProfile(
                userId: doc.data['userId'],
                username: doc.data['username'] ?? 'Unknown',
                email: doc.data['email'] ?? '',
                mainname: doc.data['mainname'],
              ))
          .where((profile) => profile.userId != _currentUserId)
          .toList();
    } catch (e) {
      print('Error fetching users: $e');
      return [];
    }
  }

  Future<void> _createGroup(String groupName, List<String> selectedUserIds) async {
    try {
      final participants = [_currentUserId!, ...selectedUserIds];
      
      // Enhanced permission strategies for group visibility
      final permissionAttempts = <List<String>>[
        // First attempt: Give all participants read access and creator write access
        [
          // All participants get read access
          ...participants.map((uid) => 'read("user:$uid")'),
          // Creator gets write/update/delete access
          'write("user:${_currentUserId}")',
          'update("user:${_currentUserId}")',
          'delete("user:${_currentUserId}")',
        ],
        // Second attempt: All participants get full access 
        [
          for (final uid in participants) ...[
            'read("user:$uid")',
            'write("user:$uid")',
            'update("user:$uid")',
            'delete("user:$uid")',
          ],
        ],
        // Third attempt: General users read with creator control
        [
          'read("users")',
          'write("user:${_currentUserId}")',
          'update("user:${_currentUserId}")',
          'delete("user:${_currentUserId}")',
        ],
        // Fourth attempt: Public read with creator control
        [
          'read("any")',
          'write("user:${_currentUserId}")',
          'update("user:${_currentUserId}")',
          'delete("user:${_currentUserId}")',
        ],
        // Final fallback: Creator only (should not happen)
        [
          'read("user:${_currentUserId}")',
          'write("user:${_currentUserId}")',
          'update("user:${_currentUserId}")',
          'delete("user:${_currentUserId}")',
        ],
      ];

      AppwriteException? lastError;
      bool created = false;
      String? groupId;
      
      for (final permissions in permissionAttempts) {
        try {
          final docId = ID.unique();
          await databases.createDocument(
            databaseId: databaseId,
            collectionId: conversationsCollectionId,
            documentId: docId,
            data: {
              'participants': participants,
              'isGroup': true,
              'groupName': groupName,
              'createdBy': _currentUserId,
            },
            permissions: permissions,
          );
          groupId = docId;
          created = true;
          print('✅ Group created successfully with ID: $docId and permissions: $permissions');
          break; // Success!
        } on AppwriteException catch (e) {
          lastError = e;
          print('❌ Group creation failed with permissions $permissions: ${e.message}');
          if (e.code != 400 && e.code != 401 && e.code != 403) {
            break; // Not a permission-related error
          }
        }
      }
      
      if (!created) {
        throw lastError ?? AppwriteException('Failed to create group conversation');
      }
      
      // Send initial welcome message to the group
      if (groupId != null) {
        await _sendWelcomeMessage(groupId, groupName, participants);
      }
      
      _fetchConversations(); // Refresh conversations
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Group "$groupName" created successfully!')),
        );
      }
    } on AppwriteException catch (e) {
      print('Group creation error: ${e.message}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error creating group: ${e.message}')),
        );
      }
    }
  }

  Future<void> _sendWelcomeMessage(String groupId, String groupName, List<String> participants) async {
    try {
      // Create a welcome message in the group
      final welcomeText = 'Welcome to "$groupName"! This group has ${participants.length} members.';
      
      // Use the same permission strategy as regular messages
      final messagePermissions = [
        // All participants get read access
        ...participants.map((uid) => 'read("user:$uid")'),
        // Creator gets write access
        'write("user:${_currentUserId}")',
        'update("user:${_currentUserId}")',
        'delete("user:${_currentUserId}")',
      ];
      
      await databases.createDocument(
        databaseId: databaseId,
        collectionId: messagesCollectionId,
        documentId: ID.unique(),
        data: {
          'conversationId': groupId,
          'senderId': _currentUserId,
          'type': 'text',
          'content': welcomeText,
        },
        permissions: messagePermissions,
      );
      
      print('✅ Welcome message sent to group $groupId');
    } catch (e) {
      print('❌ Failed to send welcome message: $e');
      // Don't throw error here as group is already created
    }
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: canPop
          ? AppBar(
              title: const Text('Chats'),
              backgroundColor: Colors.white,
              foregroundColor: Colors.black87,
              elevation: 0,
              bottom: TabBar(
                controller: _tabController,
                labelColor: Colors.green,
                unselectedLabelColor: Colors.grey,
                indicatorColor: Colors.green,
                tabs: [
                  Tab(
                    text: 'Active',
                    icon: Badge(
                      label: Text('${_conversations.length}'),
                      child: const Icon(Icons.chat),
                    ),
                  ),
                  Tab(
                    text: 'Hidden',
                    icon: Badge(
                      label: Text('${_hiddenConversations.length}'),
                      child: const Icon(Icons.visibility_off),
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'Friends',
                  icon: const Icon(Icons.people_alt_outlined),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => FriendsScreen(client: widget.client)),
                    );
                  },
                )
              ],
            )
          : PreferredSize(
              preferredSize: const Size.fromHeight(48.0),
              child: TabBar(
                controller: _tabController,
                labelColor: Colors.green,
                unselectedLabelColor: Colors.grey,
                indicatorColor: Colors.green,
                tabs: [
                  Tab(
                    text: 'Active',
                    icon: Badge(
                      label: Text('${_conversations.length}'),
                      child: const Icon(Icons.chat),
                    ),
                  ),
                  Tab(
                    text: 'Hidden',
                    icon: Badge(
                      label: Text('${_hiddenConversations.length}'),
                      child: const Icon(Icons.visibility_off),
                    ),
                  ),
                ],
              ),
            ),
      body: _isLoading
          ? Container(
              color: Colors.white,
              child: const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.green,
                      ),
                    ),
                    SizedBox(height: 16),
                    Text(
                      'Loading chats...',
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                // Active Chats Tab
                _conversations.isEmpty && !_isLoading
                    ? const Center(child: Text('No conversations yet. Tap + to start one!'))
                    : _conversations.isEmpty && _isLoading
                    ? _buildShimmerLoading()
                    : RefreshIndicator(
                        onRefresh: _fetchConversations,
                        child: _buildChatList(_conversations, isHidden: false),
                      ),
                // Hidden Chats Tab
                _hiddenConversations.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.visibility_off, size: 64, color: Colors.grey),
                            SizedBox(height: 16),
                            Text('No hidden chats', style: TextStyle(color: Colors.grey)),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _fetchConversations,
                        child: _buildChatList(_hiddenConversations, isHidden: true),
                      ),
              ],
            ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton(
            heroTag: "group_chat",
            onPressed: _showCreateGroupDialog,
            backgroundColor: Colors.green.shade700,
            mini: true,
            tooltip: 'Create Group',
            child: const Icon(Icons.group_add),
          ),
          const SizedBox(height: 8),
          FloatingActionButton(
            heroTag: "new_chat",
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => UserSearchScreen(client: widget.client)),
              ).then((_) => _fetchConversations());
            },
            backgroundColor: Colors.green,
            tooltip: 'New Message',
            child: const Icon(Icons.add_comment_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildChatList(List<Conversation> conversations, {required bool isHidden}) {
    return ListView.separated(
      itemCount: conversations.length,
      separatorBuilder: (context, index) => const Divider(height: 1, indent: 80),
      itemBuilder: (context, index) {
        final chat = conversations[index];
        
        if (isHidden) {
          // For hidden chats, only allow unhide (swipe right)
          return Dismissible(
            key: ValueKey('hidden-${chat.documentId}'),
            direction: DismissDirection.startToEnd,
            background: Container(
              alignment: Alignment.centerLeft,
              color: Colors.green.shade500,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: const Row(
                children: [
                  Icon(Icons.visibility, color: Colors.white),
                  SizedBox(width: 8),
                  Text('Unhide', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            confirmDismiss: (direction) async {
              return await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Unhide chat?'),
                      content: const Text('This chat will be moved back to your active conversations.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                        TextButton(
                          onPressed: () => Navigator.pop(context, true), 
                          child: const Text('Unhide'),
                        ),
                      ],
                    ),
                  ) ?? false;
            },
            onDismissed: (direction) async {
              _hiddenConversationIds.remove(chat.documentId);
              await _saveHiddenConversations();
              if (mounted) {
                setState(() {
                  _hiddenConversations.removeWhere((c) => c.documentId == chat.documentId);
                  _conversations.add(chat);
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Chat unhidden')),
                );
              }
            },
            child: _buildChatTile(context, chat),
          );
        } else {
          // For active chats, allow hide (left) and delete (right)
          return Dismissible(
            key: ValueKey('active-${chat.documentId}'),
            direction: DismissDirection.horizontal,
            background: Container(
              alignment: Alignment.centerLeft,
              color: Colors.red.shade500,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: const Row(
                children: [
                  Icon(Icons.delete_forever, color: Colors.white),
                  SizedBox(width: 8),
                  Text('Delete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            secondaryBackground: Container(
              alignment: Alignment.centerRight,
              color: Colors.blue.shade500,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('Hide', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  SizedBox(width: 8),
                  Icon(Icons.visibility_off, color: Colors.white),
                ],
              ),
            ),
            confirmDismiss: (direction) async {
              if (direction == DismissDirection.startToEnd) {
                // Swipe right -> Delete
                final actionText = 'Delete chat?';
                final descText = 'This chat will be deleted locally. Old messages will not be visible if the user sends new messages.';
                return await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(actionText),
                        content: Text(descText),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                          TextButton(
                            onPressed: () => Navigator.pop(context, true), 
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    ) ?? false;
              } else {
                // Swipe left -> Hide
                final actionText = 'Hide chat?';
                final descText = 'This chat will be moved to the Hidden tab.';
                return await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(actionText),
                        content: Text(descText),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                          TextButton(
                            onPressed: () => Navigator.pop(context, true), 
                            child: const Text('Hide'),
                          ),
                        ],
                      ),
                    ) ?? false;
              }
            },
            onDismissed: (direction) async {
              if (direction == DismissDirection.startToEnd) {
                await _deleteConversationLocally(chat.documentId);
              } else {
                await _hideConversationLocally(chat.documentId);
                if (mounted) {
                  setState(() {
                    _conversations.removeWhere((c) => c.documentId == chat.documentId);
                    _hiddenConversations.add(chat);
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Chat hidden')),
                  );
                }
              }
            },
            child: _buildChatTile(context, chat),
          );
        }
      },
    );
  }

  Widget _buildChatTile(BuildContext context, Conversation chat) {
    bool hasUnreadMessages = chat.unreadCount > 0;
    
    return Container(
      decoration: hasUnreadMessages ? BoxDecoration(
        color: Colors.blue.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8.0),
      ) : null,
      margin: hasUnreadMessages ? const EdgeInsets.symmetric(horizontal: 8.0, vertical: 2.0) : null,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        leading: Stack(
          children: [
            _buildAvatar(chat),
            if (hasUnreadMessages)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: const BoxDecoration(
                    color: Colors.blue,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      chat.unreadCount > 9 ? '9+' : '${chat.unreadCount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        title: Text(
          chat.displayName, 
          style: TextStyle(
            fontWeight: hasUnreadMessages ? FontWeight.bold : FontWeight.w600,
            color: hasUnreadMessages ? Colors.blue.shade800 : null,
          ),
        ),
        subtitle: chat.lastMessage != null 
            ? Text(
                chat.lastMessage!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: hasUnreadMessages ? FontWeight.w500 : FontWeight.normal,
                  color: hasUnreadMessages ? Colors.blue.shade600 : Colors.grey.shade600,
                ),
              )
            : const Text('Tap to open conversation', maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: hasUnreadMessages 
            ? Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(
                  color: Colors.blue,
                  shape: BoxShape.circle,
                ),
              )
            : null,
        onTap: () {
          // Mark conversation as read when opening
          _markConversationAsRead(chat.documentId);
          
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => IndividualChatScreen(
                client: widget.client,
                conversationId: chat.documentId,
                chatName: chat.displayName,
              ),
            ),
          ).then((_) => _fetchConversations()); // Refresh after returning
        },
      ),
    );
  }

  Future<void> _markConversationAsRead(String conversationId) async {
    try {
      // Update last seen time to current time
      _lastSeenTimes[conversationId] = DateTime.now();
      
      // Find and update the conversation's unread count
      final conversationIndex = _conversations.indexWhere((c) => c.documentId == conversationId);
      if (conversationIndex != -1) {
        _conversations[conversationIndex].unreadCount = 0;
      }
      
      // Also check hidden conversations
      final hiddenConversationIndex = _hiddenConversations.indexWhere((c) => c.documentId == conversationId);
      if (hiddenConversationIndex != -1) {
        _hiddenConversations[hiddenConversationIndex].unreadCount = 0;
      }
      
      // Save last seen times
      await _saveHiddenConversations();
      
      // Update UI
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      print('Error marking conversation as read: $e');
    }
  }

  Widget _buildAvatar(Conversation chat) {
    if (chat.isGroup) {
      // For group chats, show a group icon
      return CircleAvatar(
        radius: 28,
        backgroundColor: Colors.blue.shade100,
        child: Icon(Icons.group, size: 28, color: Colors.blue.shade700),
      );
    }

    // For 1:1 chats, show user avatar
    Widget avatar;
    bool hasImage = false;
    
    if (chat.avatarBytes != null) {
      hasImage = true;
      avatar = CircleAvatar(
        radius: 28,
        backgroundImage: MemoryImage(chat.avatarBytes!),
        backgroundColor: Colors.grey.shade200,
      );
    } else if (chat.avatarUrl != null && chat.avatarUrl!.isNotEmpty) {
      hasImage = true;
      avatar = CircleAvatar(
        radius: 28,
        backgroundImage: NetworkImage(chat.avatarUrl!),
        backgroundColor: Colors.grey.shade200,
        onBackgroundImageError: (exception, stackTrace) {
          // Fallback to text avatar if image fails to load
          print('Failed to load avatar from URL: $exception');
        },
      );
    } else {
      // Fallback to text-based avatar
      avatar = CircleAvatar(
        radius: 28,
        backgroundColor: Colors.grey.shade200,
        child: Text(
          chat.displayName.substring(0, 1).toUpperCase(),
          style: const TextStyle(fontSize: 22, color: Colors.black54),
        ),
      );
    }

    // Make avatar tappable if it has an image
    if (hasImage) {
      return GestureDetector(
        onTap: () => _showFullScreenImage(chat),
        child: avatar,
      );
    } else {
      return avatar;
    }
  }

  Future<void> _deleteConversationLocally(String conversationId) async {
    // Mark conversation as deleted with timestamp using the service
    if (_currentUserId != null) {
      await ChatDeletionService.markConversationAsDeleted(_currentUserId!, conversationId);
    }
    
    // Also add to local sets for immediate UI update
    _deletedConversationIds.add(conversationId);
    await _saveHiddenConversations();
    
    if (mounted) {
      setState(() {
        _conversations.removeWhere((c) => c.documentId == conversationId);
        _hiddenConversations.removeWhere((c) => c.documentId == conversationId);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chat deleted locally')),
      );
    }
    debugPrint('Deleted conversation locally: $conversationId');
  }

  Future<void> _hideConversationLocally(String conversationId) async {
    // Add conversation to local hidden set and save to SharedPreferences
    _hiddenConversationIds.add(conversationId);
    await _saveHiddenConversations();
    debugPrint('Hidden conversation $conversationId. Total hidden: ${_hiddenConversationIds.length}');
  }

  void _showFullScreenImage(Conversation chat) {
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => FullScreenImageViewer(
          imageBytes: chat.avatarBytes,
          imageUrl: chat.avatarUrl,
          userName: chat.displayName,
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

  Widget _buildShimmerLoading() {
    return ListView.separated(
      itemCount: 6,
      separatorBuilder: (context, index) => const Divider(height: 1, indent: 80),
      itemBuilder: (context, index) {
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          leading: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              shape: BoxShape.circle,
            ),
          ),
          title: Container(
            height: 16,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          subtitle: Container(
            height: 12,
            width: 200,
            margin: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        );
      },
    );
  }
}

class FullScreenImageViewer extends StatefulWidget {
  final Uint8List? imageBytes;
  final String? imageUrl;
  final String userName;

  const FullScreenImageViewer({
    Key? key,
    this.imageBytes,
    this.imageUrl,
    required this.userName,
  }) : super(key: key);

  @override
  _FullScreenImageViewerState createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<FullScreenImageViewer> {
  bool _isAppBarVisible = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _isAppBarVisible ? AppBar(
        backgroundColor: Colors.black.withOpacity(0.7),
        foregroundColor: Colors.white,
        title: Text(widget.userName),
        elevation: 0,
        actions: [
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
            child: Center(child: _buildImage()),
          ),
        ),
      ),
    );
  }

  Widget _buildImage() {
    if (widget.imageBytes != null) {
      return Image.memory(
        widget.imageBytes!,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) {
          return _buildErrorWidget();
        },
      );
    } else if (widget.imageUrl != null && widget.imageUrl!.isNotEmpty) {
      return Image.network(
        widget.imageUrl!,
        fit: BoxFit.contain,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Center(
            child: CircularProgressIndicator(
              color: Colors.white,
              value: loadingProgress.expectedTotalBytes != null
                  ? loadingProgress.cumulativeBytesLoaded / loadingProgress.expectedTotalBytes!
                  : null,
            ),
          );
        },
        errorBuilder: (context, error, stackTrace) {
          return _buildErrorWidget();
        },
      );
    } else {
      return _buildErrorWidget();
    }
  }

  Widget _buildErrorWidget() {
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
  }
}