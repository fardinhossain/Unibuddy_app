import 'package:flutter/material.dart';
import 'dart:async' show unawaited;
import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'dart:io';
import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class ClassInfo {
  final String id; // Appwrite document ID
  final String time;
  final String courseCode;
  final String courseName;
  final String room;
  final String day;
  final String userId;

  ClassInfo({
    required this.id,
    required this.time,
    required this.courseCode,
    required this.courseName,
    required this.room,
    required this.day,
    required this.userId,
  });

  factory ClassInfo.fromDocument(models.Document doc) {
    final map = doc.data;
    return ClassInfo(
      id: doc.$id,
      time: map['time'] ?? '',
      courseCode: map['courseCode'] ?? '',
      courseName: map['courseName'] ?? '',
      room: map['room'] ?? '',
      day: map['day'] ?? '',
      userId: map['userId'] ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'time': time,
        'courseCode': courseCode,
        'courseName': courseName,
        'room': room,
        'day': day,
        'userId': userId,
      };

  factory ClassInfo.fromJson(Map<String, dynamic> map) => ClassInfo(
        id: map['id'] ?? '',
        time: map['time'] ?? '',
        courseCode: map['courseCode'] ?? '',
        courseName: map['courseName'] ?? '',
        room: map['room'] ?? '',
        day: map['day'] ?? '',
        userId: map['userId'] ?? '',
      );
}

class ClassRoutineScreen extends StatefulWidget {
  final Client client;
  const ClassRoutineScreen({Key? key, required this.client}) : super(key: key);

  @override
  _ClassRoutineScreenState createState() => _ClassRoutineScreenState();
}

class _ClassRoutineScreenState extends State<ClassRoutineScreen> {
  late final Databases databases;
  late final Account account;
  Map<String, List<ClassInfo>>? _routineData;
  bool _isLoading = true;
  String? _currentUserId;
  List<String>? _orderedDays; // Display order of days
  bool _offlineView = false; // If true, showing cached data

  // --- IMPORTANT: FILL IN THESE IDs ---
  final String databaseId = '68aa187c00265475d0d5';
  final String collectionId = '68aa1890002cbcc44c2c';

  @override
  void initState() {
    super.initState();
    databases = Databases(widget.client);
    account = Account(widget.client);
    _fetchRoutineData();
  }

  Future<File> _getCacheFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/routine_cache.json');
  }

  Future<void> _saveCache(List<ClassInfo> all) async {
    try {
      final file = await _getCacheFile();
      await file.writeAsString(jsonEncode(all.map((e) => e.toJson()).toList()));
    } catch (_) {
      // ignore cache write errors
    }
  }

  Future<List<ClassInfo>?> _loadCache() async {
    try {
      final file = await _getCacheFile();
      if (!await file.exists()) return null;
      final text = await file.readAsString();
      final list = (jsonDecode(text) as List).cast<dynamic>();
      return list.map((e) => ClassInfo.fromJson((e as Map).cast<String, dynamic>())).toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> _fetchRoutineData() async {
    try {
      final user = await account.get();
      _currentUserId = user.$id;

      final result = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: collectionId,
        queries: [
          Query.equal('userId', _currentUserId)
        ]
      );

  final Map<String, List<ClassInfo>> groupedData = {};
      for (var document in result.documents) {
        final classInfo = ClassInfo.fromDocument(document);
        if (groupedData.containsKey(classInfo.day)) {
          groupedData[classInfo.day]!.add(classInfo);
        } else {
          groupedData[classInfo.day] = [classInfo];
        }
      }

      // Sort classes by time (using proper time comparison)
      for (final key in groupedData.keys) {
        groupedData[key]!.sort((a, b) => _sortByTime(a.time, b.time));
      }

      // Compute desired day order: Sunday, Monday, Tuesday, Wednesday, then remaining days
      const desiredOrder = [
        'Sunday',
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
      ];
      final present = groupedData.keys.toList();
      final ordered = <String>[];
      for (final d in desiredOrder) {
        if (present.contains(d) && groupedData[d] != null && groupedData[d]!.isNotEmpty) {
          ordered.add(d);
        }
      }
      // Include any unexpected day labels at the end, preserving their insertion order
      for (final d in present) {
        if (!desiredOrder.contains(d) && groupedData[d] != null && groupedData[d]!.isNotEmpty) {
          ordered.add(d);
        }
      }

      // Save flat cache
      final flat = groupedData.entries
          .expand((e) => e.value)
          .toList(growable: false);
      unawaited(_saveCache(flat));

      if (mounted) {
        setState(() {
          _routineData = groupedData;
          _orderedDays = ordered;
          _offlineView = false;
          _isLoading = false;
        });
      }
    } on AppwriteException catch (e) {
      // Log the error and try to load from cache
      // ignore: avoid_print
      print('Routine fetch failed: ${e.message}');
      // On failure, try load from cache
      final cached = await _loadCache();
      if (cached != null && cached.isNotEmpty) {
        final Map<String, List<ClassInfo>> groupedData = {};
        for (final c in cached) {
          (groupedData[c.day] ??= []).add(c);
        }
        for (final key in groupedData.keys) {
          groupedData[key]!.sort((a, b) => _sortByTime(a.time, b.time));
        }
        // Build order as before
        const desiredOrder = ['Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday'];
        final present = groupedData.keys.toList();
        final ordered = <String>[];
        for (final d in desiredOrder) {
          if (present.contains(d) && groupedData[d] != null && groupedData[d]!.isNotEmpty) {
            ordered.add(d);
          }
        }
        for (final d in present) {
          if (!desiredOrder.contains(d) && groupedData[d] != null && groupedData[d]!.isNotEmpty) {
            ordered.add(d);
          }
        }
        if (mounted) {
          setState(() {
            _routineData = groupedData;
            _orderedDays = ordered;
            _offlineView = true;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    }
  }
  Future<void> _showAddRoutineDialog() async {
    final days = const ['Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday'];
    final Set<String> selectedDays = <String>{};
    TimeOfDay? startTime;
    TimeOfDay? endTime;
    final codeController = TextEditingController();
    final nameController = TextEditingController();
    final roomController = TextEditingController();

    return showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSB) {
            return AlertDialog(
              title: const Text("Add New Class"),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Select Day(s)', style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final d in days)
                          FilterChip(
                            label: Text(d),
                            selected: selectedDays.contains(d),
                            onSelected: (sel) {
                              setSB(() {
                                if (sel) {
                                  selectedDays.add(d);
                                } else {
                                  selectedDays.remove(d);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    
                    // Start Time Picker
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final TimeOfDay? picked = await showTimePicker(
                                context: context,
                                initialTime: startTime ?? const TimeOfDay(hour: 9, minute: 0),
                              );
                              if (picked != null) {
                                setSB(() {
                                  startTime = picked;
                                });
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.access_time, color: Colors.grey),
                                  const SizedBox(width: 8),
                                  Text(
                                    startTime != null 
                                      ? _formatTimeOfDay(startTime!)
                                      : 'Start Time',
                                    style: TextStyle(
                                      color: startTime != null ? Colors.black : Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final TimeOfDay? picked = await showTimePicker(
                                context: context,
                                initialTime: endTime ?? const TimeOfDay(hour: 10, minute: 0),
                              );
                              if (picked != null) {
                                setSB(() {
                                  endTime = picked;
                                });
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.access_time, color: Colors.grey),
                                  const SizedBox(width: 8),
                                  Text(
                                    endTime != null 
                                      ? _formatTimeOfDay(endTime!)
                                      : 'End Time',
                                    style: TextStyle(
                                      color: endTime != null ? Colors.black : Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(controller: codeController, decoration: const InputDecoration(labelText: 'Course Code')),
                    const SizedBox(height: 8),
                    TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Course Name')),
                    const SizedBox(height: 8),
                    TextField(controller: roomController, decoration: const InputDecoration(labelText: 'Room')),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text("Cancel")),
                ElevatedButton(
                  onPressed: () async {
                    // Validate required fields
                    if (selectedDays.isEmpty ||
                        startTime == null ||
                        endTime == null ||
                        codeController.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please select days, times, and fill Course Code')),
                      );
                      return;
                    }

                    // Validate time order
                    if (_compareTimeOfDay(startTime!, endTime!) >= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('End time (${_formatTimeOfDay(endTime!)}) must be after start time (${_formatTimeOfDay(startTime!)})'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }

                    try {
                      // Ensure current user id
                      if (_currentUserId == null) {
                        final user = await account.get();
                        _currentUserId = user.$id;
                      }

                      final timeString = '${_formatTimeOfDay(startTime!)} - ${_formatTimeOfDay(endTime!)}';

                      for (final day in selectedDays) {
                        await databases.createDocument(
                          databaseId: databaseId,
                          collectionId: collectionId,
                          documentId: ID.unique(),
                          data: {
                            'userId': _currentUserId,
                            'day': day,
                            'time': timeString,
                            'courseCode': codeController.text.trim(),
                            'courseName': nameController.text.trim(),
                            'room': roomController.text.trim(),
                          },
                        );
                      }

                      if (mounted) Navigator.of(context).pop();
                      _fetchRoutineData(); // Refresh the list
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Added class to ${selectedDays.length} day(s).')),
                        );
                      }
                    } on AppwriteException catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Error adding class: ${e.message}')),
                        );
                      }
                    }
                  },
                  child: const Text("Save"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _generatePDF() async {
    try {
      // Show loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Generating PDF...'),
                ],
              ),
            ),
          ),
        ),
      );

      final pdf = pw.Document();

      // Add content to PDF
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(20),
          build: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Header
                pw.Container(
                  padding: const pw.EdgeInsets.only(bottom: 12),
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(
                      bottom: pw.BorderSide(width: 2, color: PdfColors.green),
                    ),
                  ),
                  child: pw.Center(
                    child: pw.Text(
                      'CLASS ROUTINE',
                      style: pw.TextStyle(
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.green,
                      ),
                    ),
                  ),
                ),
                pw.SizedBox(height: 15),

                // Routine content
                pw.Expanded(
                  child: pw.ListView(
                    children: _orderedDays?.map((day) {
                      final classes = _routineData![day]!;
                      return pw.Container(
                        margin: const pw.EdgeInsets.only(bottom: 12),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            // Day header
                            pw.Container(
                              width: double.infinity,
                              padding: const pw.EdgeInsets.all(8),
                              decoration: pw.BoxDecoration(
                                color: PdfColors.green100,
                                borderRadius: pw.BorderRadius.circular(6),
                              ),
                              child: pw.Text(
                                day.toUpperCase(),
                                style: pw.TextStyle(
                                  fontSize: 14,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColors.green800,
                                ),
                              ),
                            ),
                            pw.SizedBox(height: 6),

                            // Classes table
                            pw.Table(
                              border: pw.TableBorder.all(
                                color: PdfColors.grey300,
                                width: 0.5,
                              ),
                              columnWidths: {
                                0: const pw.FlexColumnWidth(1.5), // Time
                                1: const pw.FlexColumnWidth(2), // Course Code
                                2: const pw.FlexColumnWidth(3.5), // Course Name
                                3: const pw.FlexColumnWidth(1.5), // Room
                              },
                              children: [
                                // Table header
                                pw.TableRow(
                                  decoration: const pw.BoxDecoration(
                                    color: PdfColors.green100,
                                  ),
                                  children: [
                                    _buildTableCell('Time', isHeader: true),
                                    _buildTableCell('Code', isHeader: true),
                                    _buildTableCell('Course Name', isHeader: true),
                                    _buildTableCell('Room', isHeader: true),
                                  ],
                                ),
                                // Class rows
                                ...classes.asMap().entries.map((entry) {
                                  final index = entry.key;
                                  final classInfo = entry.value;
                                  return pw.TableRow(
                                    decoration: pw.BoxDecoration(
                                      color: index.isEven ? PdfColors.white : PdfColors.grey50,
                                    ),
                                    children: [
                                      _buildTableCell(classInfo.time),
                                      _buildTableCell(classInfo.courseCode, isBold: true),
                                      _buildTableCell(classInfo.courseName),
                                      _buildTableCell(classInfo.room),
                                    ],
                                  );
                                }),
                              ],
                            ),
                          ],
                        ),
                      );
                    }).toList() ?? [],
                  ),
                ),
              ],
            );
          },
        ),
      );

      // Close loading dialog
      if (mounted) Navigator.of(context).pop();

      // Show PDF preview
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdf.save(),
        name: 'Class_Routine_${DateFormat('yyyy_MM_dd').format(DateTime.now())}.pdf',
      );

    } catch (e) {
      // Close loading dialog if still open
      if (mounted) Navigator.of(context).pop();
      
      // Show error message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error generating PDF: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  pw.Widget _buildTableCell(String text, {bool isHeader = false, bool isBold = false}) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(6),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: isHeader ? 9 : 8,
          fontWeight: (isHeader || isBold) ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: isHeader ? PdfColors.green800 : PdfColors.grey800,
        ),
      ),
    );
  }

  // Helper methods for time handling
  String _formatTimeOfDay(TimeOfDay time) {
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  TimeOfDay? _parseTimeOfDay(String timeString) {
    try {
      final trimmed = timeString.trim();
      final RegExp timeRegex = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false);
      final match = timeRegex.firstMatch(trimmed);
      
      if (match != null) {
        final hour = int.parse(match.group(1)!);
        final minute = int.parse(match.group(2)!);
        final period = match.group(3)!.toUpperCase();
        
        int hour24 = hour;
        if (period == 'PM' && hour != 12) {
          hour24 += 12;
        } else if (period == 'AM' && hour == 12) {
          hour24 = 0;
        }
        
        return TimeOfDay(hour: hour24, minute: minute);
      }
    } catch (e) {
      // Return null if parsing fails
    }
    return null;
  }

  int _compareTimeOfDay(TimeOfDay a, TimeOfDay b) {
    final aMinutes = a.hour * 60 + a.minute;
    final bMinutes = b.hour * 60 + b.minute;
    return aMinutes.compareTo(bMinutes);
  }

  int _sortByTime(String timeA, String timeB) {
    // Extract start time from time strings
    TimeOfDay? startA, startB;
    
    if (timeA.contains(' - ')) {
      final parts = timeA.split(' - ');
      startA = _parseTimeOfDay(parts[0]);
    } else {
      startA = _parseTimeOfDay(timeA);
    }
    
    if (timeB.contains(' - ')) {
      final parts = timeB.split(' - ');
      startB = _parseTimeOfDay(parts[0]);
    } else {
      startB = _parseTimeOfDay(timeB);
    }
    
    if (startA != null && startB != null) {
      return _compareTimeOfDay(startA, startB);
    } else if (startA != null) {
      return -1; // A comes first
    } else if (startB != null) {
      return 1; // B comes first
    } else {
      return timeA.compareTo(timeB); // Fallback to string comparison
    }
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: canPop
          ? AppBar(
              title: const Text('Class Routine'),
              backgroundColor: Colors.white,
              foregroundColor: Colors.black87,
              elevation: 0,
              actions: [
                IconButton(
                  icon: const Icon(Icons.picture_as_pdf),
                  tooltip: 'Export as PDF',
                  onPressed: (_routineData != null && _routineData!.isNotEmpty) 
                    ? _generatePDF 
                    : null,
                ),
                IconButton(
                  icon: const Icon(Icons.info_outline),
                  tooltip: 'How to use',
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: const Text('How to manage classes'),
                        content: const Text(
                          '• Swipe a class left or right to delete (with confirm)\n'
                          '• Long press a class to edit\n'
                          '• Use the + button to add classes to multiple days',
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Got it')),
                        ],
                      ),
                    );
                  },
                ),
              ],
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _routineData == null || _routineData!.isEmpty
              ? const Center(child: Text('No routine found. Tap + to add one!'))
              : Column(
                  children: [
                    if (_offlineView)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        color: Colors.amber.shade100,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [
                            Icon(Icons.wifi_off, size: 16),
                            SizedBox(width: 8),
                            Text('Offline mode: showing last saved routine'),
                          ],
                        ),
                      ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _orderedDays?.length ?? 0,
                        itemBuilder: (context, index) {
                          final day = _orderedDays![index];
                          final classes = _routineData![day]!;
                          return _buildDaySection(context, day, classes);
                        },
                      ),
                    ),
                  ],
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddRoutineDialog,
        backgroundColor: Colors.green,
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildDaySection(BuildContext context, String day, List<ClassInfo> classes) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  day,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.green.shade800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...classes.map((classInfo) => _buildClassInfoTile(classInfo)),
        ],
      ),
    );
  }

  Widget _buildClassInfoTile(ClassInfo classInfo) {
    return Dismissible(
      key: ValueKey(classInfo.id),
      background: Container(
        color: Colors.red.shade100,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: const Icon(Icons.delete_outline, color: Colors.red),
      ),
      secondaryBackground: Container(
        color: Colors.red.shade100,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: const Icon(Icons.delete_outline, color: Colors.red),
      ),
      confirmDismiss: (direction) async {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Delete Class'),
            content: Text('Delete ${classInfo.courseCode}? This cannot be undone.'),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (confirm == true) {
          try {
            await databases.deleteDocument(
              databaseId: databaseId,
              collectionId: collectionId,
              documentId: classInfo.id,
            );
            _fetchRoutineData();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Class deleted successfully!')),
              );
            }
            return true;
          } on AppwriteException catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Error deleting class: ${e.message}')),
              );
            }
            return false;
          }
        }
        return false;
      },
      child: GestureDetector(
        onLongPress: () => _showEditRoutineDialog(classInfo),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12.0),
          padding: const EdgeInsets.all(16.0),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              )
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.green.shade50, Colors.green.shade100],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.green.shade200),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.green.withOpacity(0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.green.shade200),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.05),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(Icons.access_time, size: 16, color: Colors.green.shade800),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Time',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: .4,
                            color: Colors.green.shade800.withOpacity(0.8),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          classInfo.time.isEmpty ? '-' : classInfo.time,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(classInfo.courseCode, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            classInfo.room.isEmpty ? 'Room -' : classInfo.room,
                            style: TextStyle(color: Colors.green.shade800, fontWeight: FontWeight.w600, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(classInfo.courseName.isEmpty ? '-' : classInfo.courseName, style: const TextStyle(color: Colors.black87)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // _showDeleteConfirmation removed; Dismissible confirmDismiss now handles confirmation and deletion.

  Future<void> _showEditRoutineDialog(ClassInfo classInfo) async {
    final days = const ['Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday'];
    final Set<String> selectedDays = <String>{classInfo.day};
    
    // Parse existing time if it's in "start - end" format
    TimeOfDay? startTime;
    TimeOfDay? endTime;
    if (classInfo.time.contains(' - ')) {
      final parts = classInfo.time.split(' - ');
      if (parts.length == 2) {
        startTime = _parseTimeOfDay(parts[0]);
        endTime = _parseTimeOfDay(parts[1]);
      }
    } else {
      // Legacy single time format - assume 1 hour duration
      startTime = _parseTimeOfDay(classInfo.time);
      if (startTime != null) {
        endTime = TimeOfDay(
          hour: (startTime.hour + 1) % 24,
          minute: startTime.minute,
        );
      }
    }
    
    final codeController = TextEditingController(text: classInfo.courseCode);
    final nameController = TextEditingController(text: classInfo.courseName);
    final roomController = TextEditingController(text: classInfo.room);

    return showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSB) {
            return AlertDialog(
              title: const Text("Edit Class"),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Select Day(s)', style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final d in days)
                          FilterChip(
                            label: Text(d),
                            selected: selectedDays.contains(d),
                            onSelected: (sel) {
                              setSB(() {
                                if (sel) {
                                  selectedDays.add(d);
                                } else {
                                  selectedDays.remove(d);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    
                    // Start Time and End Time Pickers
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final TimeOfDay? picked = await showTimePicker(
                                context: context,
                                initialTime: startTime ?? const TimeOfDay(hour: 9, minute: 0),
                              );
                              if (picked != null) {
                                setSB(() {
                                  startTime = picked;
                                });
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.access_time, color: Colors.grey),
                                  const SizedBox(width: 8),
                                  Text(
                                    startTime != null 
                                      ? _formatTimeOfDay(startTime!)
                                      : 'Start Time',
                                    style: TextStyle(
                                      color: startTime != null ? Colors.black : Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final TimeOfDay? picked = await showTimePicker(
                                context: context,
                                initialTime: endTime ?? const TimeOfDay(hour: 10, minute: 0),
                              );
                              if (picked != null) {
                                setSB(() {
                                  endTime = picked;
                                });
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.access_time, color: Colors.grey),
                                  const SizedBox(width: 8),
                                  Text(
                                    endTime != null 
                                      ? _formatTimeOfDay(endTime!)
                                      : 'End Time',
                                    style: TextStyle(
                                      color: endTime != null ? Colors.black : Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(controller: codeController, decoration: const InputDecoration(labelText: 'Course Code')),
                    const SizedBox(height: 8),
                    TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Course Name')),
                    const SizedBox(height: 8),
                    TextField(controller: roomController, decoration: const InputDecoration(labelText: 'Room')),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text("Cancel")),
                ElevatedButton(
                  onPressed: () async {
                    if (selectedDays.isEmpty ||
                        startTime == null ||
                        endTime == null ||
                        codeController.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please select days, times, and fill Course Code')),
                      );
                      return;
                    }

                    // Validate time order
                    if (_compareTimeOfDay(startTime!, endTime!) >= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('End time (${_formatTimeOfDay(endTime!)}) must be after start time (${_formatTimeOfDay(startTime!)})'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }

                    try {
                      final timeString = '${_formatTimeOfDay(startTime!)} - ${_formatTimeOfDay(endTime!)}';
                      
                      // If only one day is selected and it's the same day, just update the existing document
                      if (selectedDays.length == 1 && selectedDays.first == classInfo.day) {
                        await databases.updateDocument(
                          databaseId: databaseId,
                          collectionId: collectionId,
                          documentId: classInfo.id,
                          data: {
                            'day': selectedDays.first,
                            'time': timeString,
                            'courseCode': codeController.text.trim(),
                            'courseName': nameController.text.trim(),
                            'room': roomController.text.trim(),
                          },
                        );
                      } else {
                        // Delete the original document
                        await databases.deleteDocument(
                          databaseId: databaseId,
                          collectionId: collectionId,
                          documentId: classInfo.id,
                        );
                        
                        // Create new documents for selected days
                        for (final day in selectedDays) {
                          await databases.createDocument(
                            databaseId: databaseId,
                            collectionId: collectionId,
                            documentId: ID.unique(),
                            data: {
                              'userId': _currentUserId,
                              'day': day,
                              'time': timeString,
                              'courseCode': codeController.text.trim(),
                              'courseName': nameController.text.trim(),
                              'room': roomController.text.trim(),
                            },
                          );
                        }
                      }
                      
                      if (mounted) Navigator.of(context).pop();
                      _fetchRoutineData();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Updated class for ${selectedDays.length} day(s).')),
                        );
                      }
                    } on AppwriteException catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Error updating class: ${e.message}')),
                        );
                      }
                    }
                  },
                  child: const Text("Save"),
                ),
              ],
            );
          },
        );
      },
    );
  }
}