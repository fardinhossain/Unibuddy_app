import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';
import 'forgot_password_dialog.dart';
import 'register_dialog.dart'; 
import 'home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:appwrite/models.dart' as models;

class LoginScreen extends StatefulWidget {
  final Client client;
  const LoginScreen({Key? key, required this.client}) : super(key: key);

  @override
  _LoginScreenState createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final Account account;
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _obscure = true;
  bool _rememberMe = false;
  // Verification removed

  String? _error;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    account = Account(widget.client);
  _loadRemembered();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
  
    super.dispose();
  }

  Future<void> _loadRemembered() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool('remember_me') ?? false;
    if (saved) {
      _rememberMe = true;
      _emailController.text = prefs.getString('login_identifier') ?? '';
      _passwordController.text = prefs.getString('login_password') ?? '';
      setState(() {});
    }
  }

  // Email verification removed

  Future<void> _signInEmail() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // Allow login by email or username
      final identifier = _emailController.text.trim();
  String emailToUse = identifier;
      
      if (!identifier.contains('@')) {
        // Treat as username: find email from profiles collection
        final databases = Databases(widget.client);
        final List<models.Document> docs = (await databases.listDocuments(
          databaseId: '68aa187c00265475d0d5',
          collectionId: '68acd78d00297bc1b51a',
          queries: [Query.equal('username', identifier)],
        )).documents;
        if (docs.isEmpty) {
          throw AppwriteException('Username not found');
        }
  emailToUse = docs.first.data['email'];
      } else {
        // Email login path; nothing else to resolve now
      }

      // Try to login with the entered password
      String passwordToUse = _passwordController.text;
      bool loginSuccessful = false;

      try {
        await account.createEmailPasswordSession(
          email: emailToUse,
          password: passwordToUse,
        );
        loginSuccessful = true;
      } on AppwriteException catch (loginError) {
        // No fallback to DB-stored passwords. If this fails, the password is incorrect.
        throw loginError;
      }

      if (loginSuccessful) {
        // Email verification removed; proceed after successful session creation
        if (mounted) {
          // Persist a local session hint for offline splash routing
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('has_session', true);
          if (_rememberMe) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('remember_me', true);
            await prefs.setString('login_identifier', identifier);
            await prefs.setString('login_password', passwordToUse); // Use the working password
          } else {
            final prefs = await SharedPreferences.getInstance();
            await prefs.remove('remember_me');
            await prefs.remove('login_identifier');
            await prefs.remove('login_password');
          }
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => HomeScreen(client: widget.client)),
          );
        }
      }
    } on AppwriteException catch (e) {
      setState(() {
        _error = e.message;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _showRegisterDialog() {
    showDialog(
      context: context,
      builder: (_) => RegisterDialog(
        account: account,
        client: widget.client, // <-- THIS LINE IS UPDATED
        parentContext: context,
      ),
    );
  }
  
  void _showForgotPasswordDialog() {
      showDialog(
          context: context,
          builder: (context) => ForgotPasswordDialog(
            account: account,
            client: widget.client,
          ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32.0),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    alignment: Alignment.center,
                    child: SizedBox(
                      width: 160,
                      height: 160,
                      child: Image.asset(
                        'assets/images/unibuddyLogo.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Welcome Back',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.black87),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Sign in to continue',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 40),
                  if (_error != null) ...[
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.red, fontSize: 14),
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: _buildInputDecoration(hint: 'Email or Username', icon: Icons.email_outlined),
                    validator: (value) {
                      if (value == null || value.isEmpty) return 'Required';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscure,
                    decoration: _buildInputDecoration(hint: 'Password', icon: Icons.lock_outline).copyWith(
                      suffixIcon: IconButton(
                        icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                     validator: (value) {
                      if (value == null || value.length < 8) {
                        return 'Password must be at least 8 characters';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Checkbox(
                        value: _rememberMe,
                        onChanged: (v) => setState(() => _rememberMe = v ?? false),
                      ),
                      const Text('Remember me'),
                      const Spacer(),
                      TextButton(
                        onPressed: _showForgotPasswordDialog,
                        child: const Text('Forgot password?', style: TextStyle(color: Colors.green)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                   if (_isLoading)
                    const Center(child: CircularProgressIndicator())
                  else
                    ElevatedButton(
                      onPressed: _signInEmail,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Sign In', style: TextStyle(fontSize: 18, color: Colors.white)),
                    ),
                  const SizedBox(height: 32),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text("Don't have an account?", style: TextStyle(color: Colors.grey.shade600)),
                      TextButton(
                        onPressed: _showRegisterDialog,
                        child: const Text('Create account', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                      ),
                    ],
                  ),
                  // Verification flow removed
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _buildInputDecoration({required String hint, required IconData icon}) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon, color: Colors.grey.shade400),
      filled: true,
      fillColor: Colors.grey.shade100,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
    );
  }
}