import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:appwrite/appwrite.dart';
import 'package:app_links/app_links.dart';
import 'screens/reset_password_screen.dart';
import 'screens/splash_screen.dart';
import 'services/notification_service.dart';
import 'services/appwrite_holder.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  Client client = Client()
      .setEndpoint('https://nyc.cloud.appwrite.io/v1')
      .setProject('6894b8fe000da610eca2');

  AppwriteHolder.setClient(client);

  runApp(UniBuddyApp(client: client));
}

class UniBuddyApp extends StatefulWidget {
  final Client client;
  const UniBuddyApp({Key? key, required this.client}) : super(key: key);

  @override
  State<UniBuddyApp> createState() => _UniBuddyAppState();
}

class _UniBuddyAppState extends State<UniBuddyApp> {
  late final AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;
  late final Account account;

  @override
  void initState() {
    super.initState();
    account = Account(widget.client);
    _initAppLinks();
    // Initialize local notifications (timezone-aware)
    NotificationService().init();
    
    // Set up notification tap handling
    NotificationService.onNotificationTapped = _handleNotificationTap;
    
    // Auto-hide system navigator/status bars after 5 seconds
    Future.delayed(const Duration(seconds: 5), () {
      // Use immersiveSticky so bars can be revealed with a swipe and auto-hide again
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    });
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    super.dispose();
  }

  Future<void> _initAppLinks() async {
    _appLinks = AppLinks();
    _linkSubscription = _appLinks.uriLinkStream.listen((uri) {
      _handleDeepLink(uri);
    });
    final initialUri = await _appLinks.getInitialAppLink();
    if (initialUri != null) {
      _handleDeepLink(initialUri);
    }
  }

  void _handleDeepLink(Uri uri) {
    if (uri.scheme == 'unibuddy' && uri.host == 'reset') {
      final userId = uri.queryParameters['userId'];
      final secret = uri.queryParameters['secret'];
      if (userId != null && secret != null) {
        navigatorKey.currentState?.push(
          MaterialPageRoute(
            builder: (context) => ResetPasswordScreen(
              account: account,
              userId: userId,
              secret: secret,
            ),
          ),
        );
      }
    }
  }

  void _handleNotificationTap(String? payload) {
    if (payload != null && payload.startsWith('task:')) {
      // Extract task ID from payload
      final taskId = payload.substring(5);
      print('Task notification tapped: $taskId');
      
      // Navigate to tasks screen or show alarm dialog
      // For now, just print - you can enhance this to show the specific task
      navigatorKey.currentState?.pushNamed('/tasks');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UniBuddy',
      navigatorKey: navigatorKey,
      theme: ThemeData(
        primarySwatch: Colors.green,
        fontFamily: 'Poppins',
      ),
  home: SplashScreen(client: widget.client),
    );
  }
}