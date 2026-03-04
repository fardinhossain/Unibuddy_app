import 'package:flutter/material.dart';
import 'dart:async' show unawaited;
import 'dart:typed_data';
import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'login_screen.dart'; // For navigating back on logout
import 'package:shared_preferences/shared_preferences.dart';

class ProfileScreen extends StatefulWidget {
  final Client client;
  const ProfileScreen({Key? key, required this.client}) : super(key: key);

  @override
  _ProfileScreenState createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final Account account;
  late final Databases databases;
  late final Storage storage;
  String? _userName;
  String? _userEmail;
  String? _currentUserId;
  String? _profileImageUrl;
  Uint8List? _profileImageBytes;
  String? _username;
  bool _isLoading = true;
  // avatarUrl is the canonical field used to store the profile image view URL

  // Database configuration
  final String databaseId = '68aa187c00265475d0d5';
  final String profilesCollectionId = '68acd78d00297bc1b51a';
  final String bucketId = '68acd9fb0000960970f2';
  final String projectId = '6894b8fe000da610eca2';

  @override
  void initState() {
    super.initState();
    account = Account(widget.client);
    databases = Databases(widget.client);
    storage = Storage(widget.client);
    _getUserInfo();
  }

  Future<void> _getUserInfo() async {
    try {
      final user = await account.get();
      _currentUserId = user.$id;

      // Try to get profile information from database
      final profileResult = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: profilesCollectionId,
        queries: [
          Query.equal('userId', _currentUserId!),
          Query.orderDesc(r'$updatedAt'),
        ],
      );

      String? profileImageUrl;
      String? username;

      if (profileResult.documents.isNotEmpty) {
        final profileDoc = profileResult.documents.first;
        username = profileDoc.data['username'];
        // Only backfill when missing/empty; never overwrite a user-changed username
        if (username == null || username.toString().trim().isEmpty) {
          final derived = await _fallbackUsername();
          try {
            await databases.updateDocument(
              databaseId: databaseId,
              collectionId: profilesCollectionId,
              documentId: profileDoc.$id,
              data: {'username': derived},
            );
            username = derived;
          } on AppwriteException catch (e) {
            debugPrint('Backfill username failed: ${e.message}');
            username = derived;
          }
        } else {
          // Persist the current username for convenience
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('last_registered_username', username.toString().trim());
          } catch (_) {}
        }
        
        // Check if the profile has a 'mainname' field, if not, add it
        if (profileDoc.data['mainname'] == null || profileDoc.data['mainname'].toString().trim().isEmpty) {
          await _addMainNameToProfile(profileDoc.$id, user.name);
        }
        
        // Resolve which attribute holds the profile image reference
        final imageKey = await _resolveImageAttributeKey(profileDoc.data);
        if (imageKey != null) {
          final idOrUrl = profileDoc.data[imageKey];
          if (idOrUrl != null && idOrUrl is String && idOrUrl.isNotEmpty) {
            if (idOrUrl.startsWith('http')) {
              profileImageUrl = idOrUrl; // stored as absolute URL
            } else {
              // assume stored as Storage fileId; fetch bytes via SDK so public read isn't required
              unawaited(_loadAvatarBytes(idOrUrl));
            }
            debugPrint('Profile avatar URL: $profileImageUrl');
          }
        }
      } else {
  // No profile document yet: create a minimal one so username appears (use preferred)
  final derived = await _fallbackUsername();
        try {
          await databases.createDocument(
            databaseId: databaseId,
            collectionId: profilesCollectionId,
            documentId: ID.unique(),
            data: {
              'userId': _currentUserId!,
              'username': derived,
              'email': user.email,
              'mainname': user.name,
            },
            permissions: [
              Permission.read(Role.any()),
              Permission.write(Role.user(_currentUserId!)),
              Permission.update(Role.user(_currentUserId!)),
              Permission.delete(Role.user(_currentUserId!)),
            ],
          );
        } on AppwriteException catch (e) {
          debugPrint('Create minimal profile failed: ${e.message}');
        }
        username = derived;
      }

      if (mounted) {
        setState(() {
          _userName = user.name;
          _userEmail = user.email;
          _username = username;
          _profileImageUrl = profileImageUrl;
          if (profileImageUrl != null) _profileImageBytes = null;
          _isLoading = false;
        });
      }
    } on AppwriteException catch (e) {
      debugPrint('getUserInfo failed: ${e.message}');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<String> _fallbackUsername() async {
    if (_username != null && _username!.trim().isNotEmpty) return _username!;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('last_registered_username');
      if (saved != null && saved.trim().isNotEmpty) return saved.trim();
    } catch (_) {}
    final me = await account.get();
    final email = me.email;
    // derive from email prefix or name
    final derived = (email.contains('@') ? email.split('@').first : me.name)
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\-\.]'), '')
        .toLowerCase();
    return derived.isEmpty ? 'user_${me.$id.substring(0, 6)}' : derived;
  }

  Future<void> _logout() async {
    try {
      await account.deleteSession(sessionId: 'current');
      // Clear local session hint
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('has_session', false);
      } catch (_) {}
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => LoginScreen(client: widget.client)),
          (Route<dynamic> route) => false,
        );
      }
    } on AppwriteException catch (e) {
      debugPrint('Logout failed: ${e.message}');
    }
  }

  Future<String?> _resolveImageAttributeKey([Map<String, dynamic>? sample]) async => 'avatarUrl';

  Future<void> _uploadProfileImage() async {
    final typeGroup = const XTypeGroup(label: 'images', extensions: ['jpg', 'jpeg', 'png', 'gif', 'webp']);
    final xFile = await openFile(acceptedTypeGroups: [typeGroup]);
    if (xFile == null) return;

    try {
      // Ensure we have the current user id for permissions
      _currentUserId ??= (await account.get()).$id;

      // Upload image to storage
      Future<models.File> createWithPerms() => storage.createFile(
            bucketId: bucketId,
            fileId: ID.unique(),
            file: InputFile.fromPath(path: xFile.path, filename: p.basename(xFile.path)),
            permissions: [
              // Allow everyone to read the avatar; allow the owner to write/update/delete
              Permission.read(Role.any()),
              Permission.write(Role.user(_currentUserId!)),
              Permission.update(Role.user(_currentUserId!)),
              Permission.delete(Role.user(_currentUserId!)),
            ],
          );
      Future<models.File> createWithoutPerms() => storage.createFile(
            bucketId: bucketId,
            fileId: ID.unique(),
            file: InputFile.fromPath(path: xFile.path, filename: p.basename(xFile.path)),
          );

      models.File uploadedFile;
      try {
        uploadedFile = await createWithPerms();
      } on AppwriteException catch (e) {
        // Buckets with File Security disabled ignore per-file permissions; some setups can 401/403.
        debugPrint('createFile with perms failed: code=${e.code}, message=${e.message}');
        // Retry without permissions
        uploadedFile = await createWithoutPerms();
      }

  // Update profile in database with the uploaded fileId (skips if unknown attribute)
  await _updateProfileInDatabase(profileImageId: uploadedFile.$id);
  // Also fetch bytes immediately for display
  unawaited(_loadAvatarBytes(uploadedFile.$id));

      // Refresh user info
      _getUserInfo();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile image updated successfully!')),
        );
      }
    } on AppwriteException catch (e) {
      if (mounted) {
        final msg = e.message ?? 'Unknown error';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error uploading image: $msg')),
        );
      }
    }
  }

  Future<void> _loadAvatarBytes(String fileId) async {
    try {
      // Use non-transforming view endpoint to avoid plan restrictions on preview
      final bytes = await storage.getFileView(
        bucketId: bucketId,
        fileId: fileId,
      );
      if (mounted) {
        setState(() {
          _profileImageBytes = bytes;
          _profileImageUrl = null; // prefer bytes when available
        });
      }
    } on AppwriteException catch (e) {
      debugPrint('loadAvatarBytes failed: ${e.code} ${e.message}');
    }
  }

  Future<void> _addMainNameToProfile(String profileDocId, String? realName) async {
    try {
      if (realName != null && realName.trim().isNotEmpty) {
        await databases.updateDocument(
          databaseId: databaseId,
          collectionId: profilesCollectionId,
          documentId: profileDocId,
          data: {'mainname': realName},
        );
        debugPrint('Added real name "$realName" to profile $profileDocId');
      }
    } on AppwriteException catch (e) {
      debugPrint('Failed to add mainname to profile: ${e.message}');
    }
  }

  Future<void> _updateProfileInDatabase({String? profileImageId, String? newUsername, String? newMainName}) async {
    try {
      // Check if profile exists
      final profileResult = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: profilesCollectionId,
        queries: [
          Query.equal('userId', _currentUserId!),
          Query.orderDesc(r'$updatedAt'),
        ],
      );

      Map<String, dynamic> data = {};
      
      // Add mainname if provided
      if (newMainName != null && newMainName.isNotEmpty) {
        data['mainname'] = newMainName;
      }
      
      // Add username if provided
      if (newUsername != null && newUsername.isNotEmpty) {
        data['username'] = newUsername;
      }
      
      // Resolve correct image attribute to use when writing (only if it exists on doc)
      String? imageKey;
        if (profileResult.documents.isNotEmpty) {
        imageKey = await _resolveImageAttributeKey(profileResult.documents.first.data);
        if (profileImageId != null && imageKey != null) {
          final isUrlField = imageKey.toLowerCase().contains('url');
          if (isUrlField) {
            final base = widget.client.endPoint; // includes /v1
            final viewUrl = '$base/storage/buckets/$bucketId/files/$profileImageId/view?project=$projectId';
            data[imageKey] = viewUrl;
          } else {
            data[imageKey] = profileImageId;
          }
        }
      }

      if (profileResult.documents.isNotEmpty) {
        // Update existing profile
        final currentId = profileResult.documents.first.$id;
        try {
          await databases.updateDocument(
            databaseId: databaseId,
            collectionId: profilesCollectionId,
            documentId: currentId,
            data: data,
          );
        } on AppwriteException catch (e) {
          // If unauthorized to update (older doc missing permissions), create a fresh one with proper permissions
          if (e.code == 401 || e.code == 403) {
            final uname = await _fallbackUsername();
            final me = await account.get();
            await databases.createDocument(
              databaseId: databaseId,
              collectionId: profilesCollectionId,
              documentId: ID.unique(),
              data: {
                'userId': _currentUserId!,
                'username': uname,
                'email': me.email,
                'mainname': me.name, // Store the real name from Auth
                ...data,
              },
              permissions: [
                Permission.read(Role.user(_currentUserId!)),
                Permission.write(Role.user(_currentUserId!)),
                Permission.update(Role.user(_currentUserId!)),
                Permission.delete(Role.user(_currentUserId!)),
              ],
            );
          } else {
            rethrow;
          }
        }
      } else {
        // Create new profile
        data['userId'] = _currentUserId!;
        final uname = await _fallbackUsername();
        final me = await account.get();
        // If an image was uploaded, store the view URL in avatarUrl on first create
        if (profileImageId != null) {
          final base = widget.client.endPoint; // includes /v1
          final viewUrl = '$base/storage/buckets/$bucketId/files/$profileImageId/view?project=$projectId';
          data['avatarUrl'] = viewUrl;
        }
        await databases.createDocument(
          databaseId: databaseId,
          collectionId: profilesCollectionId,
          documentId: ID.unique(),
          data: {
            ...data,
            'username': uname,
            'email': me.email,
            'mainname': me.name, // Store the real name from Auth
          },
          permissions: [
            Permission.read(Role.user(_currentUserId!)),
            Permission.write(Role.user(_currentUserId!)),
            Permission.update(Role.user(_currentUserId!)),
            Permission.delete(Role.user(_currentUserId!)),
          ],
        );
      }
    } on AppwriteException catch (e) {
      debugPrint('Error updating profile: ${e.message}');
      rethrow;
    }
  }

  Future<void> _showEditProfileDialog() async {
    final nameController = TextEditingController(text: _userName ?? '');
    final usernameController = TextEditingController(text: _username ?? '');

    return showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("Edit Profile"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: usernameController,
                decoration: const InputDecoration(
                  labelText: 'Username',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () async {
                final newName = nameController.text.trim();
                final newUsername = usernameController.text.trim();
                if ((newName.isEmpty || newName == _userName) && (newUsername.isEmpty || newUsername == _username)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Nothing to update')),
                  );
                  return;
                }

                try {
                  // Update display name in Appwrite Account
                  if (newName.isNotEmpty && newName != _userName) {
                    await account.updateName(name: newName);
                    // Also update mainname in profile document
                    await _updateProfileInDatabase(newMainName: newName);
                  }
                  // Update username in profile document (optional)
                  if (newUsername.isNotEmpty && newUsername != _username) {
                    await _updateProfileInDatabase(newUsername: newUsername);
                    // Remember the new username for future convenience (e.g., login by username)
                    try {
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setString('last_registered_username', newUsername);
                    } catch (_) {}
                    if (mounted) setState(() { _username = newUsername; });
                  }
                  if (mounted) Navigator.of(context).pop();
                  _getUserInfo(); // Refresh user info
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Profile updated successfully!')),
                    );
                  }
                } on AppwriteException catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Error updating profile: ${e.message}')),
                    );
                  }
                }
              },
              child: const Text("Save"),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: canPop
          ? AppBar(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black87,
              elevation: 0,
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                // --- Profile Header ---
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24.0, horizontal: 16.0),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: _uploadProfileImage,
                        child: Stack(
                          children: [
                            Builder(builder: (context) {
                              ImageProvider<Object>? avatarProvider;
                              if (_profileImageBytes != null) {
                                avatarProvider = MemoryImage(_profileImageBytes!);
                              } else if (_profileImageUrl != null) {
                                avatarProvider = NetworkImage(_profileImageUrl!);
                              }
                              return CircleAvatar(
                                radius: 40,
                                backgroundColor: Colors.green,
                                backgroundImage: avatarProvider,
                                onBackgroundImageError: avatarProvider != null && _profileImageBytes == null
                                    ? (_, __) {
                                        // Fallback to authenticated bytes if public fetch fails
                                        if (_profileImageUrl != null) {
                                          final m = RegExp(r"/files/([^/]+)/(preview|view)").firstMatch(_profileImageUrl!);
                                          final fid = m != null ? m.group(1) : null;
                                          if (fid != null) unawaited(_loadAvatarBytes(fid));
                                        }
                                        if (mounted) setState(() => _profileImageUrl = null);
                                      }
                                    : null,
                                child: avatarProvider == null
                                    ? const Icon(Icons.person, size: 50, color: Colors.white)
                                    : null,
                              );
                            }),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: const BoxDecoration(
                                  color: Colors.green,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.camera_alt,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _userName ?? 'Your Name',
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (_username != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                '@$_username',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.green.shade600,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              _userEmail ?? 'your.email@example.com',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),

                // --- Menu Options ---
                _buildProfileMenuItem(
                  icon: Icons.edit_outlined,
                  title: 'Edit Profile',
                  onTap: _showEditProfileDialog,
                ),
                _buildProfileMenuItem(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy Policy',
                  onTap: () {},
                ),
                _buildProfileMenuItem(
                  icon: Icons.help_outline,
                  title: 'Help and Support',
                  onTap: () {},
                ),
                _buildProfileMenuItem(
                  icon: Icons.settings_outlined,
                  title: 'Settings',
                  onTap: () {},
                ),
                _buildProfileMenuItem(
                  icon: Icons.people_outline,
                  title: 'Invite a Friend',
                  onTap: () {},
                ),
                _buildProfileMenuItem(
                  icon: Icons.logout,
                  title: 'Log Out',
                  onTap: _logout,
                  isLogout: true,
                ),
              ],
            ),
    );
  }

  // Helper widget for menu items
  Widget _buildProfileMenuItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool isLogout = false,
  }) {
    return ListTile(
      leading: Icon(icon, color: isLogout ? Colors.red : Colors.grey.shade700),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: isLogout ? Colors.red : Colors.black87,
        ),
      ),
      trailing: isLogout
          ? null
          : const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
      onTap: onTap,
    );
  }
}