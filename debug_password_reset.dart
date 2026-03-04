import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';

void main() {
  runApp(DebugPasswordResetApp());
}

class DebugPasswordResetApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: DebugPasswordResetScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class DebugPasswordResetScreen extends StatefulWidget {
  @override
  _DebugPasswordResetScreenState createState() => _DebugPasswordResetScreenState();
}

class _DebugPasswordResetScreenState extends State<DebugPasswordResetScreen> {
  final TextEditingController _emailController = TextEditingController();
  String _output = '';
  bool _isLoading = false;

  void _addOutput(String message) {
    setState(() {
      _output += '${DateTime.now().toString().substring(11, 19)}: $message\n';
    });
  }

  Future<void> _createCollection() async {
    setState(() {
      _isLoading = true;
      _output = '';
    });

    try {
      _addOutput('⚠️ Collection creation requires admin privileges');
      _addOutput('Please create the collection manually in Appwrite Console:');
      _addOutput('');
      _addOutput('1. Go to Appwrite Console → Databases');
      _addOutput('2. Select your database');
      _addOutput('3. Click "Create Collection"');
      _addOutput('4. Collection ID: password_reset_codes');
      _addOutput('5. Name: Password Reset Codes');
      _addOutput('');
      _addOutput('Required attributes:');
      _addOutput('- email (String, Size: 255, Required)');
      _addOutput('- code (String, Size: 6, Required)');
      _addOutput('- expires_at (DateTime, Required)');
      _addOutput('- used (Boolean, Required, Default: false)');
      _addOutput('');
      _addOutput('✅ Instructions provided!');
      
    } catch (e) {
      _addOutput('❌ Error: $e');
    }
    
    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _testPasswordReset() async {
    if (_emailController.text.isEmpty) {
      _addOutput('❌ Please enter an email');
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      _addOutput('Testing password reset for: ${_emailController.text}');
      
      Client client = Client()
          .setEndpoint('https://cloud.appwrite.io/v1')
          .setProject('68aa187c002505bd9ab3');
      
      Functions functions = Functions(client);
      
      _addOutput('Calling Appwrite Function...');
      
      final execution = await functions.createExecution(
        functionId: '68bb2816003b49139ad1',
        body: '{"email": "${_emailController.text}", "code": "123456"}',
      );
      
      _addOutput('Function execution ID: ${execution.$id}');
      _addOutput('Function status: ${execution.status}');
      _addOutput('Function response: ${execution.responseBody}');
      
      if (execution.status == 'completed') {
        _addOutput('✅ Function executed successfully!');
        if (execution.responseBody.isNotEmpty) {
          _addOutput('Response details: ${execution.responseBody}');
        }
      } else if (execution.status == 'failed') {
        _addOutput('❌ Function failed!');
        _addOutput('Error details: ${execution.responseBody}');
      } else {
        _addOutput('ℹ️ Function status: ${execution.status}');
      }
      
    } catch (e) {
      _addOutput('❌ Error: $e');
    }
    
    setState(() {
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Debug Password Reset'),
        backgroundColor: Colors.deepPurple,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            TextField(
              controller: _emailController,
              decoration: InputDecoration(
                labelText: 'Test Email',
                border: OutlineInputBorder(),
              ),
            ),
            SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _createCollection,
                    child: Text('1. Collection Guide'),
                  ),
                ),
                SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _testPasswordReset,
                    child: Text('2. Test Function'),
                  ),
                ),
              ],
            ),
            SizedBox(height: 16),
            Expanded(
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  border: Border.all(color: Colors.grey[300]!),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    _output.isEmpty ? 'Output will appear here...' : _output,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ),
            if (_isLoading)
              Padding(
                padding: const EdgeInsets.only(top: 16.0),
                child: CircularProgressIndicator(),
              ),
          ],
        ),
      ),
    );
  }
}
