import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';

class LoginScreen extends StatefulWidget {
  final Client client;
  const LoginScreen({super.key, required this.client});

  @override
  LoginScreenState createState() => LoginScreenState();
}

class LoginScreenState extends State<LoginScreen> {
  late final Account account;
  final _email = TextEditingController();
  final _pass  = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    account = Account(widget.client);
  }

  Future<void> _signInEmail() async {
  Future<void> signInEmail() async {
    try {
      await account.createEmailPasswordSession(
        email: _email.text.trim(),
        password: _pass.text.trim(),
      );
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/home');
    } on AppwriteException catch (e) {
      setState(() => _error = e.message);
    }
  }
  Future<void> signInGoogle() async {
    await account.createOAuth2Session(
      provider: OAuthProvider.google,
      success: 'http://localhost/success.html',
      failure: 'http://localhost/failure.html',
    );
    // After browser redirect, Appwrite sets your session automatically
  }

  @override
  Widget build(BuildContext ctx) {
    return Scaffold(
      body: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_error != null)
              Text(_error!, style: TextStyle(color: Colors.red)),
            TextField(
              controller: _email,
              decoration: InputDecoration(labelText: 'Email'),
            ),
            TextField(
              controller: _pass,
              decoration: InputDecoration(labelText: 'Password'),
              obscureText: true,
            ),
            SizedBox(height: 20),
            ElevatedButton(
              onPressed: signInEmail,
              child: Text('Sign in with Email'),
            ),
            SizedBox(height: 16),
            ElevatedButton(
              onPressed: signInGoogle,
              child: Text('Sign in with Google'),
            ),
          ],
        ),
      ),
    );
  }
}