import 'package:appwrite/appwrite.dart';

class AppwriteHolder {
  static Client? _client;
  static set client(Client? c) => _client = c;
  static Client? get client => _client;

  static void setClient(Client c) => _client = c;

  static Account? get account => _client != null ? Account(_client!) : null;
  static Databases? get databases => _client != null ? Databases(_client!) : null;
}
