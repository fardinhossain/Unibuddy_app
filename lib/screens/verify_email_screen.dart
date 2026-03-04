import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';

class VerifyEmailScreen extends StatefulWidget {
  final Account account;
  final String userId;
  final String secret;

  const VerifyEmailScreen({super.key, required this.account, required this.userId, required this.secret});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  bool _isLoading = false;
  String? _error;

  Future<void> _verify() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      await widget.account.updateVerification(userId: widget.userId, secret: widget.secret);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Email verified! You can sign in now.'), backgroundColor: Colors.green));
        Navigator.of(context).pop();
      }
    } on AppwriteException catch (e) {
      setState(() { _error = e.message; });
    } finally {
      if (mounted) setState(() { _isLoading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verify Email')),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('Tap verify to complete your email verification.'),
            const SizedBox(height: 16),
            if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 16),
            _isLoading
                ? const CircularProgressIndicator()
                : ElevatedButton(onPressed: _verify, child: const Text('Verify')),
          ],
        ),
      ),
    );
  }
}
