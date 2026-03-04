import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';
import 'login_screen.dart';
import 'gpa_calculator_screen.dart';
import 'cover_page_screen.dart';
import 'profile_screen.dart';
import 'class_routine_screen.dart';
import 'chat_list_screen.dart';
import 'polls_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'tasks_screen.dart';

class HomeScreen extends StatefulWidget {
  final Client client;
  const HomeScreen({Key? key, required this.client}) : super(key: key);

  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final Account account;
  String? _userName;
  int _currentIndex = 0; // 0: Home, 1: Tasks, 2: Schedule, 3: Notices, 4: Profile

  @override
  void initState() {
    super.initState();
    account = Account(widget.client);
    _getUserName();
  }

  Future<void> _getUserName() async {
    try {
      final user = await account.get();
      if (!mounted) return;
      setState(() {
        _userName = user.name;
      });
    } on AppwriteException catch (e) {
      debugPrint(e.message);
    }
  }

  Future<void> _logout() async {
    try {
      await account.deleteSession(sessionId: 'current');
      // Clear local session hint so offline launch doesn't auto-login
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message ?? 'An error occurred during logout.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
  final titles = ['Home', 'Tasks', 'Chats', 'Routines', 'Profile'];

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        leading: _currentIndex != 0
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Back',
                onPressed: () => setState(() => _currentIndex = 0),
              )
            : null,
        title: Text(_currentIndex == 0 ? 'Welcome, ${_userName ?? ''}' : titles[_currentIndex]),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
        actions: [
          if (_currentIndex == 1)
            IconButton(
              icon: const Icon(Icons.info_outline),
              tooltip: 'How to use Tasks',
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (_) => const AlertDialog(
                    title: Text('How to manage tasks'),
                    content: Text(
                      '• Swipe a task left or right to delete (Undo available)\n'
                      '• Tap a task to edit details\n'
                      '• Tap the star to mark as important (gold)\n'
                      '• Check the circle to complete or un-complete\n'
                      '• Use the + button to add a new task',
                    ),
                  ),
                );
              },
            ),
          IconButton(
            icon: const Icon(Icons.logout_outlined),
            onPressed: _logout,
            tooltip: 'Logout',
          ),
        ],
      ),
      body: _buildBodyForIndex(_currentIndex),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _currentIndex,
        onTap: (i) => setState(() => _currentIndex = i),
        selectedItemColor: Colors.green,
        unselectedItemColor: Colors.black54,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_outlined), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.check_circle_outline), label: 'Tasks'),
          BottomNavigationBarItem(icon: Icon(Icons.chat_bubble_outline), label: 'Chats'),
          BottomNavigationBarItem(icon: Icon(Icons.schedule_outlined), label: 'Routines'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }

  Widget _buildBodyForIndex(int index) {
    switch (index) {
      case 0:
        return _buildHomeGrid(context);
      case 1:
        return const TasksScreen();
      case 2:
        return ChatListScreen(client: widget.client);
      case 3:
        return ClassRoutineScreen(client: widget.client);
      case 4:
        return ProfileScreen(client: widget.client);
      default:
        return _buildHomeGrid(context);
    }
  }

  Widget _buildHomeGrid(BuildContext context) {
    return GridView.count(
      padding: const EdgeInsets.all(24.0),
      crossAxisCount: 2,
      crossAxisSpacing: 20,
      mainAxisSpacing: 20,
      children: [
        _buildFeatureCard(
          label: 'Tasks',
          icon: Icons.check_circle_outline,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const TasksScreen()),
            );
          },
        ),
        _buildFeatureCard(
          label: 'Class Routine',
          icon: Icons.schedule_outlined,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => ClassRoutineScreen(client: widget.client)),
            );
          },
        ),
        _buildFeatureCard(
          label: 'CGPA Calc',
          icon: Icons.calculate_outlined,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => GpaCalculatorScreen(client: widget.client)),
            );
          },
        ),
        _buildFeatureCard(
          label: 'Cover Page',
          icon: Icons.description_outlined,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const CoverPageScreen()),
            );
          },
        ),
        _buildFeatureCard(
          label: 'Chat',
          icon: Icons.chat_bubble_outline,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => ChatListScreen(client: widget.client)),
            );
          },
        ),
        _buildFeatureCard(
          label: 'Polls',
          icon: Icons.poll_outlined,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => PollsScreen(client: widget.client)),
            );
          },
        ),
      ],
    );
  }

  Widget _buildFeatureCard({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 48,
              color: Colors.green,
            ),
            const SizedBox(height: 12),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Tasks placeholder removed; now using full TasksScreen
