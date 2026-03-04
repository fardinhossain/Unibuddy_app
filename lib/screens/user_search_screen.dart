import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'individual_chat_screen.dart';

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

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      userId: map['userId'],
      username: map['username'],
      email: map['email'],
      mainname: map['mainname'], // Include mainname in factory
    );
  }

  // Get display name with priority: mainname > username > email prefix
  String get displayName {
    if (mainname != null && mainname!.trim().isNotEmpty) {
      return mainname!;
    }
    if (username.isNotEmpty) {
      return username;
    }
    if (email.contains('@')) {
      return email.split('@').first;
    }
    return 'User $userId';
  }
}

class UserSearchScreen extends StatefulWidget {
  final Client client;
  const UserSearchScreen({Key? key, required this.client}) : super(key: key);

  @override
  _UserSearchScreenState createState() => _UserSearchScreenState();
}

class _UserSearchScreenState extends State<UserSearchScreen> {
  late final Databases databases;
  late final Account account;
  String? _currentUserId;

  final TextEditingController _searchController = TextEditingController();
  List<UserProfile> _searchResults = [];
  bool _isLoading = false;

  final String databaseId = '68aa187c00265475d0d5';
  final String profilesCollectionId = '68acd78d00297bc1b51a';
  final String conversationsCollectionId = '68acbfb5002d830b765a';
  final String friendRequestsCollectionId = 'friend_requests';
  final String friendshipsCollectionId = 'friendships';

  @override
  void initState() {
    super.initState();
    databases = Databases(widget.client);
    account = Account(widget.client);
    _getCurrentUser();
  }

  String _dmId(String a, String b) {
    final sorted = [a, b]..sort();
    final input = '${sorted[0]}|${sorted[1]}';
    // Two 32-bit accumulators mixed, encoded base36 => short and valid [a-z0-9]
    int h1 = 0x811C9DC5; // seed
    int h2 = 0x9E3779B9; // golden ratio seed
    for (final c in input.codeUnits) {
      h1 = ((h1 ^ c) * 0x01000193) & 0xFFFFFFFF; // FNV-1a step
      h2 = (h2 + c + ((h2 << 6) & 0xFFFFFFFF) + ((h2 >> 2) & 0xFFFFFFFF)) & 0xFFFFFFFF; // Jenkins mix
    }
    final part1 = h1.toUnsigned(32).toRadixString(36);
    final part2 = h2.toUnsigned(32).toRadixString(36);
    return 'dm_${part1}${part2}'; // typically <= 3 + 7 + 7 = 17 chars
  }

  Future<void> _getCurrentUser() async {
    try {
      final user = await account.get();
      _currentUserId = user.$id;
    } catch (e) {
      print('Error getting current user: $e');
    }
  }

  void _searchUsers(String query) async {
    if (query.isEmpty) {
      setState(() => _searchResults = []);
      return;
    }

    setState(() => _isLoading = true);
    try {
      // Enhanced search - try multiple approaches
      List<UserProfile> allResults = [];

      // 1. Exact username match (highest priority)
      try {
        final exactUsernameResult = await databases.listDocuments(
          databaseId: databaseId,
          collectionId: profilesCollectionId,
          queries: [Query.equal('username', query.trim())],
        );
        allResults.addAll(exactUsernameResult.documents.map((doc) => UserProfile.fromMap(doc.data)));
      } catch (e) {
        print('Exact username search error: $e');
      }

      // 2. Search by username (partial match)
      if (allResults.isEmpty) {
        try {
          final usernameResult = await databases.listDocuments(
            databaseId: databaseId,
            collectionId: profilesCollectionId,
            queries: [Query.search('username', query)],
          );
          allResults.addAll(usernameResult.documents.map((doc) => UserProfile.fromMap(doc.data)));
        } catch (e) {
          print('Username search error: $e');
        }
      }

      // 3. Search by mainname if username search doesn't yield results
      if (allResults.isEmpty) {
        try {
          final mainnameResult = await databases.listDocuments(
            databaseId: databaseId,
            collectionId: profilesCollectionId,
            queries: [Query.search('mainname', query)],
          );
          allResults.addAll(mainnameResult.documents.map((doc) => UserProfile.fromMap(doc.data)));
        } catch (e) {
          print('Mainname search error: $e');
        }
      }

      // 4. Search by email if other searches don't yield results
      if (allResults.isEmpty) {
        try {
          final emailResult = await databases.listDocuments(
            databaseId: databaseId,
            collectionId: profilesCollectionId,
            queries: [Query.search('email', query)],
          );
          allResults.addAll(emailResult.documents.map((doc) => UserProfile.fromMap(doc.data)));
        } catch (e) {
          print('Email search error: $e');
        }
      }

      // Remove duplicates and exclude current user
      final uniqueResults = <String, UserProfile>{};
      for (final profile in allResults) {
        if (profile.userId != _currentUserId && !uniqueResults.containsKey(profile.userId)) {
          uniqueResults[profile.userId] = profile;
        }
      }

      setState(() {
        _searchResults = uniqueResults.values.toList();
      });
    } on AppwriteException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Search error: ${e.message}')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _startConversation(UserProfile otherUser) async {
    if (_currentUserId == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final canonicalId = _dmId(_currentUserId!, otherUser.userId);

      // 1) Try to fetch canonical conversation by deterministic id
      models.Document? convo;
      try {
        convo = await databases.getDocument(
          databaseId: databaseId,
          collectionId: conversationsCollectionId,
          documentId: canonicalId,
        );
      } catch (_) {}

      String conversationId;
      if (convo != null) {
        conversationId = convo.$id;
      } else {
        // 2) Fallback to legacy/non-canonical 1:1 that has both participants
        final existingConversations = await databases.listDocuments(
          databaseId: databaseId,
          collectionId: conversationsCollectionId,
          queries: [
            Query.equal('isGroup', false),
            Query.contains('participants', _currentUserId!),
            Query.contains('participants', otherUser.userId),
            Query.orderDesc(r'$updatedAt'),
          ],
        );

        if (existingConversations.documents.isNotEmpty) {
          final existing = existingConversations.documents.first;
          conversationId = existing.$id;
          // Attempt to broaden read permissions for visibility
          final repairAttempts = <List<String>>[
            [
              'read("user:${_currentUserId}")',
              'read("user:${otherUser.userId}")',
              'write("user:${_currentUserId}")',
              'update("user:${_currentUserId}")',
              'delete("user:${_currentUserId}")',
            ],
            [
              'read("users/verified")',
              'write("user:${_currentUserId}")',
              'update("user:${_currentUserId}")',
              'delete("user:${_currentUserId}")',
            ],
            [
              'read("users")',
              'write("user:${_currentUserId}")',
              'update("user:${_currentUserId}")',
              'delete("user:${_currentUserId}")',
            ],
            [
              'read("any")',
              'write("user:${_currentUserId}")',
              'update("user:${_currentUserId}")',
              'delete("user:${_currentUserId}")',
            ],
          ];
          for (final perms in repairAttempts) {
            try {
              await databases.updateDocument(
                databaseId: databaseId,
                collectionId: conversationsCollectionId,
                documentId: conversationId,
                data: {},
                permissions: perms,
              );
              break;
            } on AppwriteException catch (e) {
              if (e.code == 401 || e.code == 403) continue;
            }
          }
        } else {
          // 3) Create conversation using ID.unique() instead of canonical ID
          final data = {
            'participants': [_currentUserId, otherUser.userId],
            'isGroup': false,
            'createdBy': _currentUserId,
          };
          final attempts = <List<String>>[
            [
              'read("user:${_currentUserId}")',
              'read("user:${otherUser.userId}")',
              'write("user:${_currentUserId}")',
              'update("user:${_currentUserId}")',
              'delete("user:${_currentUserId}")',
            ],
            [
              'read("users/verified")',
              'write("user:${_currentUserId}")',
              'update("user:${_currentUserId}")',
              'delete("user:${_currentUserId}")',
            ],
            [
              'read("users")',
              'write("user:${_currentUserId}")',
              'update("user:${_currentUserId}")',
              'delete("user:${_currentUserId}")',
            ],
            [
              'read("any")',
              'write("user:${_currentUserId}")',
              'update("user:${_currentUserId}")',
              'delete("user:${_currentUserId}")',
            ],
          ];
          models.Document? created;
          AppwriteException? lastErr;
          for (final perms in attempts) {
            try {
              created = await databases.createDocument(
                databaseId: databaseId,
                collectionId: conversationsCollectionId,
                documentId: ID.unique(),
                data: data,
                permissions: perms,
              );
              break;
            } on AppwriteException catch (e) {
              lastErr = e;
            }
          }
          if (created == null) {
            throw lastErr ?? Exception('Failed to create conversation');
          }
          conversationId = created.$id;
          
          // Debug: Show success message
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Chat created successfully with ID: ${conversationId.substring(0, 8)}...')),
            );
          }
        }
      }

      if (mounted) {
        Navigator.of(context).pop();
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => IndividualChatScreen(
              client: widget.client,
              conversationId: conversationId,
              chatName: otherUser.displayName, // Use display name instead of username
            ),
          ),
        );
      }
    } on AppwriteException catch (e) {
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to start chat: ${e.message}')),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to start chat: $e')),
        );
      }
    }

  }

    Future<void> _sendFriendRequest(String otherUserId) async {
      if (_currentUserId == null) return;
      try {
        final data = {
          'fromUserId': _currentUserId,
          'toUserId': otherUserId,
          'status': 'pending',
        };

        final attempts = <List<String>>[
          [
            'read("user:${_currentUserId}")',
            'write("user:${_currentUserId}")',
            'update("user:${_currentUserId}")',
            'delete("user:${_currentUserId}")',
            'read("user:$otherUserId")',
          ],
          [
            'read("users/verified")',
            'write("user:${_currentUserId}")',
            'update("user:${_currentUserId}")',
            'delete("user:${_currentUserId}")',
          ],
          [
            'read("users")',
            'write("user:${_currentUserId}")',
            'update("user:${_currentUserId}")',
            'delete("user:${_currentUserId}")',
          ],
          [
            'read("any")',
            'write("user:${_currentUserId}")',
            'update("user:${_currentUserId}")',
            'delete("user:${_currentUserId}")',
          ],
          [
            'read("user:${_currentUserId}")',
            'write("user:${_currentUserId}")',
            'update("user:${_currentUserId}")',
            'delete("user:${_currentUserId}")',
          ],
        ];

        models.Document? created;
        AppwriteException? lastErr;
        for (final perms in attempts) {
          try {
            created = await databases.createDocument(
              databaseId: databaseId,
              collectionId: friendRequestsCollectionId,
              documentId: ID.unique(),
              data: data,
              permissions: perms,
            );
            break;
          } on AppwriteException catch (e) {
            lastErr = e;
          }
        }
        if (created == null) throw lastErr ?? Exception('Failed to send friend request');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Friend request sent')));
          setState(() {});
        }
      } on AppwriteException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: ${e.message}')));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
        }
      }
    }

    Future<String?> _friendStatus(String otherUserId) async {
      if (_currentUserId == null) return null;
      try {
        // Pending outgoing
        try {
          final outgoing = await databases.listDocuments(
            databaseId: databaseId,
            collectionId: friendRequestsCollectionId,
            queries: [
              Query.equal('fromUserId', _currentUserId!),
              Query.equal('toUserId', otherUserId),
              Query.equal('status', 'pending'),
            ],
          );
          if (outgoing.total > 0) return 'pending';
        } catch (_) {}

        // Incoming
        try {
          final incoming = await databases.listDocuments(
            databaseId: databaseId,
            collectionId: friendRequestsCollectionId,
            queries: [
              Query.equal('fromUserId', otherUserId),
              Query.equal('toUserId', _currentUserId!),
              Query.equal('status', 'pending'),
            ],
          );
          if (incoming.total > 0) return 'incoming';
        } catch (_) {}

        // Friendship check (best-effort; schema may differ)
        try {
          final friends = await databases.listDocuments(
            databaseId: databaseId,
            collectionId: friendshipsCollectionId,
            queries: [
              Query.search('participants', _currentUserId!),
              Query.search('participants', otherUserId),
            ],
          );
          if (friends.total > 0) return 'friends';
        } catch (_) {}
      } catch (_) {}
      return null;
    }

    @override
    Widget build(BuildContext context) {
      return Scaffold(
        appBar: AppBar(title: const Text('Find people')),
        body: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            children: [
              TextField(
                controller: _searchController,
                onSubmitted: _searchUsers,
                decoration: InputDecoration(
                  hintText: 'Search by username or email',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _isLoading
                      ? const Padding(
                          padding: EdgeInsets.all(8.0),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        )
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            _searchUsers('');
                          },
                        ),
                  border: const OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.search,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _searchResults.isEmpty
                    ? const Center(child: Text('No results'))
                    : ListView.separated(
                        itemCount: _searchResults.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final user = _searchResults[index];
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: Colors.green.shade100,
                              child: Text(
                                user.displayName.isNotEmpty ? user.displayName[0].toUpperCase() : '?',
                                style: TextStyle(color: Colors.green.shade700, fontWeight: FontWeight.bold),
                              ),
                            ),
                            title: Text(user.displayName, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('@${user.username}', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                                Text(user.email, style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                              ],
                            ),
                            trailing: FutureBuilder<String?>(
                              future: _friendStatus(user.userId),
                              builder: (context, snapshot) {
                                final status = snapshot.data;
                                if (status == 'friends') return const Chip(label: Text('Friends'));
                                if (status == 'pending') return const Chip(label: Text('Requested'));
                                if (status == 'incoming') return const Chip(label: Text('Requested you'));
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Add Friend',
                                      icon: const Icon(Icons.person_add_alt_1),
                                      onPressed: () => _sendFriendRequest(user.userId),
                                    ),
                                    IconButton(
                                      tooltip: 'Chat',
                                      icon: const Icon(Icons.chat_bubble_outline, color: Colors.green),
                                      onPressed: () => _startConversation(user),
                                    ),
                                  ],
                                );
                              },
                            ),
                            onTap: () => _startConversation(user),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      );
    }
}