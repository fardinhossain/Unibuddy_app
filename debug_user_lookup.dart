import 'dart:io';
import 'package:appwrite/appwrite.dart';

void main() async {
  print('🔍 Debugging user lookup for password reset...');
  
  // Initialize Appwrite client
  final client = Client();
  client
    .setEndpoint('https://cloud.appwrite.io/v1')
    .setProject('68aa187c002505bd9ab3');
  
  final databases = Databases(client);
  const databaseId = '68aa187c00265475d0d5';
  const collectionId = '68acd78d00297bc1b51a';
  
  // Email to search for
  const email = 'nidraferen@gmail.com';
  
  try {
    print('📋 Listing all users in the collection...');
    
    // Get all users
    final response = await databases.listDocuments(
      databaseId: databaseId,
      collectionId: collectionId,
      queries: [Query.limit(100)],
    );
    
    print('📊 Found ${response.total} total users');
    print('📄 Retrieved ${response.documents.length} documents');
    
    if (response.documents.isEmpty) {
      print('❌ No users found in the collection');
      return;
    }
    
    print('\n👥 User details:');
    for (int i = 0; i < response.documents.length; i++) {
      final doc = response.documents[i];
      final userEmail = doc.data['email'];
      final username = doc.data['username'];
      
      print('${i + 1}. ID: ${doc.$id}');
      print('   Email: "$userEmail"');
      print('   Username: "$username"');
      print('   Email matches target: ${userEmail == email}');
      print('   Email (lowercase) matches: ${userEmail?.toLowerCase() == email.toLowerCase()}');
      print('');
    }
    
    // Now try specific search for our email
    print('🔍 Searching specifically for: $email');
    
    try {
      final searchResponse = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: collectionId,
        queries: [Query.equal('email', email)],
      );
      
      print('📊 Direct search found: ${searchResponse.documents.length} matches');
      
      if (searchResponse.documents.isNotEmpty) {
        final user = searchResponse.documents.first;
        print('✅ Found user: ${user.$id}');
        print('   Email: ${user.data['email']}');
      }
      
    } catch (searchError) {
      print('❌ Search failed: $searchError');
    }
    
  } catch (e) {
    print('💥 Error: $e');
  }
  
  print('\n✅ Debug complete. Check the output above.');
}
