import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';
import 'home_screen.dart';
import 'login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:io';

class AuthGate extends StatefulWidget {
  final Client client;
  const AuthGate({Key? key, required this.client}) : super(key: key);

  @override
  _AuthGateState createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Account account;

  @override
  void initState() {
    super.initState();
    account = Account(widget.client);
  }

  Future<bool> _checkLoginStatus() async {
    try {
      // If we already have a local hint, short-circuit true to avoid flicker
      final prefs = await SharedPreferences.getInstance();
      final hinted = prefs.getBool('has_session') ?? false;
      if (hinted) return true;

      // Try a quick online check with a short timeout
      await account.get().timeout(const Duration(seconds: 2));
      return true; // Online and logged in
    } on TimeoutException {
      // Network slow/offline: fall back to local flag
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('has_session') ?? false;
    } on SocketException catch (_) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('has_session') ?? false;
    } catch (_) {
      // On any error (e.g., DNS/offline), fall back to local flag
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('has_session') ?? false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _checkLoginStatus(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasData && snapshot.data == true) {
          // User is logged in, go to HomeScreen
          return HomeScreen(client: widget.client);
        } else {
          // User is not logged in, go to LoginScreen
          return LoginScreen(client: widget.client);
        }
      },
    );
  }
}
