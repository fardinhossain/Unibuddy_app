import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';
// Using Permission/Role helpers for document permissions

class FriendsScreen extends StatefulWidget {
  final Client client;
  const FriendsScreen({Key? key, required this.client}) : super(key: key);

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen>
    with SingleTickerProviderStateMixin {
  late final Databases databases;
  late final Account account;
  String? _currentUserId;

  bool _loadingFriends = true;
  bool _loadingRequests = true;

  final String databaseId = '68aa187c00265475d0d5';
  final String profilesCollectionId = '68acd78d00297bc1b51a';
  // These collection IDs assume you created them in Appwrite with these ids.
  final String friendRequestsCollectionId = 'friend_requests';
  final String friendshipsCollectionId = 'friendships';

  List<_FriendUser> _friends = [];
  List<_FriendRequest> _incoming = [];

  @override
  void initState() {
    super.initState();
    databases = Databases(widget.client);
    account = Account(widget.client);
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final me = await account.get();
      _currentUserId = me.$id;
      await Future.wait([
        _fetchFriends(),
        _fetchIncomingRequests(),
      ]);
    } catch (e) {
      // ignore
    }
  }

  Future<void> _fetchFriends() async {
    if (_currentUserId == null) return;
    setState(() => _loadingFriends = true);
    try {
      final res = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: friendshipsCollectionId,
        queries: [Query.contains('members', _currentUserId!)],
      );
      final items = <_FriendUser>[];
      for (final doc in res.documents) {
        final members = List<String>.from(doc.data['members'] ?? const []);
        final fid = members.firstWhere((id) => id != _currentUserId, orElse: () => '');
        if (fid.isEmpty) continue;
        // fetch profile
        final prof = await databases.listDocuments(
          databaseId: databaseId,
          collectionId: profilesCollectionId,
          queries: [Query.equal('userId', fid)],
        );
        String username = 'Unknown';
        String email = '';
        if (prof.documents.isNotEmpty) {
          username = prof.documents.first.data['username'] ?? 'Unknown';
          email = prof.documents.first.data['email'] ?? '';
        }
        items.add(_FriendUser(userId: fid, username: username, email: email, friendshipDocId: doc.$id));
      }
      if (mounted) setState(() => _friends = items);
    } catch (e) {
      // ignore errors in UI; optionally show snackbar later
    } finally {
      if (mounted) setState(() => _loadingFriends = false);
    }
  }

  Future<void> _fetchIncomingRequests() async {
    if (_currentUserId == null) return;
    setState(() => _loadingRequests = true);
    try {
      // Also fetch friendships to filter out requests from users who are already friends
      final friendsRes = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: friendshipsCollectionId,
        queries: [Query.contains('members', _currentUserId!)],
      );
      final existingFriendIds = <String>{};
      for (final doc in friendsRes.documents) {
        final members = List<String>.from(doc.data['members'] ?? const []);
        final other = members.firstWhere((id) => id != _currentUserId, orElse: () => '');
        if (other.isNotEmpty) existingFriendIds.add(other);
      }

      final res = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: friendRequestsCollectionId,
        queries: [
          Query.equal('toUserId', _currentUserId!),
          Query.equal('status', 'pending'),
        ],
      );
      final items = <_FriendRequest>[];
      for (final doc in res.documents) {
        final fromId = doc.data['fromUserId'] as String?;
        if (fromId == null) continue;
        // Skip if already friends (acceptance might have failed to delete the request due to permissions)
        if (existingFriendIds.contains(fromId)) continue;
        final prof = await databases.listDocuments(
          databaseId: databaseId,
          collectionId: profilesCollectionId,
          queries: [Query.equal('userId', fromId)],
        );
        String username = 'Unknown';
        String email = '';
        if (prof.documents.isNotEmpty) {
          username = prof.documents.first.data['username'] ?? 'Unknown';
          email = prof.documents.first.data['email'] ?? '';
        }
        items.add(_FriendRequest(
          requestDocId: doc.$id,
          fromUserId: fromId,
          username: username,
          email: email,
        ));
      }
      if (mounted) setState(() => _incoming = items);
    } catch (e) {
      // ignore
    } finally {
      if (mounted) setState(() => _loadingRequests = false);
    }
  }

  Future<void> _acceptRequest(_FriendRequest req) async {
    if (_currentUserId == null) return;
    try {
      // Create friendship with robust permission attempts
      final data = {
        'members': [req.fromUserId, _currentUserId],
      };
      final attempts = <List<String>>[
        [
          'read("user:${req.fromUserId}")',
          'write("user:${req.fromUserId}")',
          'update("user:${req.fromUserId}")',
          'delete("user:${req.fromUserId}")',
          'read("user:${_currentUserId}")',
          'write("user:${_currentUserId}")',
          'update("user:${_currentUserId}")',
          'delete("user:${_currentUserId}")',
        ],
        [
          'read("user:${req.fromUserId}/verified")',
          'write("user:${req.fromUserId}/verified")',
          'update("user:${req.fromUserId}/verified")',
          'delete("user:${req.fromUserId}/verified")',
          'read("user:${_currentUserId}/verified")',
          'write("user:${_currentUserId}/verified")',
          'update("user:${_currentUserId}/verified")',
          'delete("user:${_currentUserId}/verified")',
        ],
        [
          'read("users")',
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
      AppwriteException? lastErr;
      for (final perms in attempts) {
        try {
          await databases.createDocument(
            databaseId: databaseId,
            collectionId: friendshipsCollectionId,
            documentId: ID.unique(),
            data: data,
            permissions: perms,
          );
          lastErr = null;
          break;
        } on AppwriteException catch (e) {
          lastErr = e;
        }
      }
      if (lastErr != null) throw lastErr;
      // Delete request instead of updating status (schema allows only 'pending')
      try {
        await databases.deleteDocument(
          databaseId: databaseId,
          collectionId: friendRequestsCollectionId,
          documentId: req.requestDocId,
        );
      } on AppwriteException catch (e) {
        // If we don't have permission to delete (e.g., request created with requester-only perms), ignore silently
        if (e.code != 401 && e.code != 403) rethrow;
      }
      await Future.wait([
        _fetchIncomingRequests(),
        _fetchFriends(),
      ]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Friend request accepted')),
        );
      }
    } on AppwriteException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${e.message}')),
        );
      }
    }
  }

  Future<void> _declineRequest(_FriendRequest req) async {
    try {
      // Delete the request instead of updating status (schema allows only 'pending')
      try {
        await databases.deleteDocument(
          databaseId: databaseId,
          collectionId: friendRequestsCollectionId,
          documentId: req.requestDocId,
        );
      } on AppwriteException catch (e) {
        if (e.code != 401 && e.code != 403) rethrow;
      }
      await _fetchIncomingRequests();
    } on AppwriteException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${e.message}')),
        );
      }
    }
  }

  Future<void> _removeFriend(_FriendUser f) async {
    try {
      await databases.deleteDocument(
        databaseId: databaseId,
        collectionId: friendshipsCollectionId,
        documentId: f.friendshipDocId,
      );
      await _fetchFriends();
    } on AppwriteException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${e.message}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Friends'),
          bottom: const TabBar(tabs: [
            Tab(text: 'Friends'),
            Tab(text: 'Requests'),
          ]),
        ),
        body: TabBarView(
          children: [
            _buildFriendsList(),
            _buildRequestsList(),
          ],
        ),
      ),
    );
  }

  Widget _buildFriendsList() {
    if (_loadingFriends) return const Center(child: CircularProgressIndicator());
    if (_friends.isEmpty) {
      return const Center(
        child: Text('No friends yet'),
      );
    }
    return RefreshIndicator(
      onRefresh: _fetchFriends,
      child: ListView.separated(
        itemCount: _friends.length,
        separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
        itemBuilder: (context, i) {
          final f = _friends[i];
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.green.shade100,
              child: Text(f.username.substring(0, 1).toUpperCase(), style: TextStyle(color: Colors.green.shade700)),
            ),
            title: Text(f.username),
            subtitle: Text(f.email),
            trailing: IconButton(
              icon: const Icon(Icons.person_remove),
              onPressed: () => _removeFriend(f),
              tooltip: 'Remove',
            ),
          );
        },
      ),
    );
  }

  Widget _buildRequestsList() {
    if (_loadingRequests) return const Center(child: CircularProgressIndicator());
    if (_incoming.isEmpty) {
      return const Center(child: Text('No pending requests'));
    }
    return RefreshIndicator(
      onRefresh: _fetchIncomingRequests,
      child: ListView.builder(
        itemCount: _incoming.length,
        itemBuilder: (context, i) {
          final req = _incoming[i];
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Colors.blue.shade100,
                child: Text(req.username.substring(0, 1).toUpperCase(), style: TextStyle(color: Colors.blue.shade700)),
              ),
              title: Text(req.username),
              subtitle: Text(req.email),
              trailing: Wrap(
                spacing: 8,
                children: [
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.redAccent),
                    onPressed: () => _declineRequest(req),
                    tooltip: 'Decline',
                  ),
                  IconButton(
                    icon: const Icon(Icons.check_circle, color: Colors.green),
                    onPressed: () => _acceptRequest(req),
                    tooltip: 'Accept',
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FriendUser {
  final String userId;
  final String username;
  final String email;
  final String friendshipDocId;
  _FriendUser({required this.userId, required this.username, required this.email, required this.friendshipDocId});
}

class _FriendRequest {
  final String requestDocId;
  final String fromUserId;
  final String username;
  final String email;
  _FriendRequest({required this.requestDocId, required this.fromUserId, required this.username, required this.email});
}
