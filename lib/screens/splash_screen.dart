import 'package:flutter/material.dart';
import 'dart:async';
import 'package:appwrite/appwrite.dart';
import 'auth_gate.dart';
import 'home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SplashScreen extends StatefulWidget {
  final Client client;
  const SplashScreen({Key? key, required this.client}) : super(key: key);

  @override
  _SplashScreenState createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hasSession = prefs.getBool('has_session') ?? false;

      if (!mounted) return;

      if (hasSession) {
        // If we've seen a successful login before, skip the wait and go to Home.
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => HomeScreen(client: widget.client)),
        );
      } else {
        // First-time or no prior session: show splash briefly then go to AuthGate.
        Timer(const Duration(seconds: 3), () {
          if (!mounted) return;
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (context) => AuthGate(client: widget.client)),
          );
        });
      }
    } catch (_) {
      // On any issue reading prefs, fall back to AuthGate after brief delay
      Timer(const Duration(seconds: 2), () {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => AuthGate(client: widget.client)),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // App Logo
                    SizedBox(
                      width: 120,
                      height: 120,
                      child: Image.asset(
                        'assets/images/unibuddyLogo.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(height: 30),
                    const Text(
                      'UNI BUDDY',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 16.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Developed by',
                    style: TextStyle(color: Colors.black54),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 20,
                    child: Image.asset(
                      'assets/images/novosofticon.png',
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stack) => Image.asset(
                        'assets/icon/novosofticon.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}