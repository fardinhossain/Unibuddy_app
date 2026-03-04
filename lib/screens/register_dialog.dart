import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';
import 'package:shared_preferences/shared_preferences.dart';
// import 'home_screen.dart'; // Not used now; we wait for email verification before login

class RegisterDialog extends StatefulWidget {
  final Account account;
  final Client client; // Add client to the constructor
  final BuildContext parentContext;

  const RegisterDialog({
    Key? key,
    required this.account,
    required this.client, // Make client required
    required this.parentContext,
  }) : super(key: key);

  @override
  _RegisterDialogState createState() => _RegisterDialogState();
}

class _RegisterDialogState extends State<RegisterDialog> {
  final _nameCtl = TextEditingController();
  final _emailCtl = TextEditingController();
  final _passCtl = TextEditingController();
  final _usernameCtl = TextEditingController();
  String? _error;
  bool _loading = false;
  bool _accountCreated = false;
  bool _obscurePassword = true;

  late final Databases databases;
  final String databaseId = '68aa187c00265475d0d5';
  final String profilesCollectionId = '68acd78d00297bc1b51a';

  @override
  void initState() {
    super.initState();
    // Use the client passed from the parent widget
    databases = Databases(widget.client);
  }

  Future<void> _register() async {
    if (_nameCtl.text.isEmpty ||
        _emailCtl.text.isEmpty ||
        _passCtl.text.isEmpty ||
        _usernameCtl.text.isEmpty) {
      setState(() {
        _error = "All fields are required";
      });
      return;
    }

    // Validate username format
    final username = _usernameCtl.text.trim();
    if (username.length < 3) {
      setState(() {
        _error = "Username must be at least 3 characters long";
      });
      return;
    }
    
    if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(username)) {
      setState(() {
        _error = "Username can only contain letters, numbers, and underscores";
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _accountCreated = false;
    });

    try {
      // Check if username already exists
      final existingUser = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: profilesCollectionId,
        queries: [Query.equal('username', username)],
      );
      
      if (existingUser.documents.isNotEmpty) {
        setState(() {
          _error = "Username '$username' is already taken. Please choose another.";
          _loading = false;
        });
        return;
      }

      final user = await widget.account.create(
        userId: ID.unique(),
        email: _emailCtl.text.trim(),
        password: _passCtl.text,
        name: _nameCtl.text.trim(),
      );

      // Set success state immediately after account creation
      setState(() {
        _accountCreated = true;
      });

      // Try to create the profile document, but don't fail the registration if it doesn't work
      try {
        await databases.createDocument(
          databaseId: databaseId,
          collectionId: profilesCollectionId,
          documentId: ID.unique(),
          data: {
            'userId': user.$id,
            'username': _usernameCtl.text.trim(),
            'email': _emailCtl.text.trim(),
            'mainname': _nameCtl.text.trim(), // Add mainname field
          },
          permissions: [
            Permission.read(Role.any()), // Allow anyone to read profiles for search
            Permission.write(Role.user(user.$id)),
            Permission.update(Role.user(user.$id)),
            Permission.delete(Role.user(user.$id)),
          ],
        );
      } catch (profileError) {
        // Log the profile creation error but don't fail the registration
        print('Profile creation failed: $profileError');
      }

      // Persist the chosen username locally to fix any later sync issues
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('last_registered_username', _usernameCtl.text.trim());
      } catch (_) {}

      if (mounted) {
        Navigator.pop(context); // Close dialog
        ScaffoldMessenger.of(widget.parentContext).showSnackBar(
          const SnackBar(
            content: Text('Hey, your account is all set up! 🎉 Sign in to your new account.'), 
            backgroundColor: Colors.green,
            duration: Duration(seconds: 4),
          ),
        );
      }
    } on AppwriteException catch (e) {
      // Only show error if account creation itself failed
      if (!_accountCreated) {
        setState(() {
          _error = e.message;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("Create Account"),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_accountCreated)
              const Padding(
                padding: EdgeInsets.only(bottom: 16.0),
                child: Text(
                  'Hey, your account is all set up! 🎉 Sign in to your new account.',
                  style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16.0),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
            TextField(controller: _nameCtl, decoration: const InputDecoration(labelText: 'Name')),
            TextField(controller: _usernameCtl, decoration: const InputDecoration(labelText: 'Unique Username')),
            TextField(controller: _emailCtl, decoration: const InputDecoration(labelText: 'Email')),
            TextField(
              controller: _passCtl, 
              decoration: InputDecoration(
                labelText: 'Password',
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () {
                    setState(() {
                      _obscurePassword = !_obscurePassword;
                    });
                  },
                ),
              ), 
              obscureText: _obscurePassword,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text("Cancel")),
        if (_loading)
          const CircularProgressIndicator()
        else if (_accountCreated)
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(), 
            child: const Text("Close"),
          )
        else
          ElevatedButton(onPressed: _register, child: const Text("Register")),
      ],
    );
  }
}
