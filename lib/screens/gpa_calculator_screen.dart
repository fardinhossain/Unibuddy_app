import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';

// Updated data model to handle marks-based input
class Course {
  String? documentId; // To identify the document in the database
  String courseName;  // Course name field
  double credit;
  double midterm;     // 0-20 (for regular courses)
  double finalExam;   // 0-30 (for regular courses) / 0-40 (for lab courses)
  double attendance;  // 0-10 (for both)
  double classTest;   // 0-15 (for regular courses)
  double assignment;  // 0-25 (for regular courses)
  
  // Lab course specific fields
  double performance; // 0-10 (for lab courses)
  double labReport;   // 0-20 (for lab courses)
  double labProject;  // 0-20 (for lab courses)
  
  // Direct GPA input fields
  double? directGPA;  // For direct GPA input mode
  bool isDirectGPAMode; // Flag to indicate if using direct GPA or calculated from marks
  bool showInDisplay; // Flag to show course in Course GPAs display even without name

  Course({
    this.documentId, 
    this.courseName = '',
    this.credit = 3.0, 
    this.midterm = 0.0,
    this.finalExam = 0.0,
    this.attendance = 0.0,
    this.classTest = 0.0,
    this.assignment = 0.0,
    this.performance = 0.0,
    this.labReport = 0.0,
    this.labProject = 0.0,
    this.directGPA,
    this.isDirectGPAMode = false,
    this.showInDisplay = false,
  });

  factory Course.fromMap(Map<String, dynamic> map, String documentId) {
    return Course(
      documentId: documentId,
      courseName: map['courseName'] as String? ?? '',
      credit: (map['credit'] as num?)?.toDouble() ?? 3.0,
      midterm: (map['midterm'] as num?)?.toDouble() ?? 0.0,
      finalExam: (map['finalExam'] as num?)?.toDouble() ?? 0.0,
      attendance: (map['attendance'] as num?)?.toDouble() ?? 0.0,
      classTest: (map['classTest'] as num?)?.toDouble() ?? 0.0,
      assignment: (map['assignment'] as num?)?.toDouble() ?? 0.0,
      performance: (map['performance'] as num?)?.toDouble() ?? 0.0,
      labReport: (map['labReport'] as num?)?.toDouble() ?? 0.0,
      labProject: (map['labProject'] as num?)?.toDouble() ?? 0.0,
      directGPA: (map['directGPA'] as num?)?.toDouble(),
      isDirectGPAMode: map['isDirectGPAMode'] as bool? ?? false,
      showInDisplay: map['showInDisplay'] as bool? ?? false,
    );
  }

  // Calculate total percentage for this course
  double get totalPercentage {
    if (credit == 1.0) {
      // Lab course calculation: Attendance(10%) + Performance(10%) + Lab Report(20%) + Lab Project(20%) + Final(40%)
      return attendance + performance + labReport + labProject + finalExam;
    } else {
      // Regular course calculation: Midterm(20%) + Final(30%) + Attendance(10%) + Class Test(15%) + Assignment(25%)
      return midterm + finalExam + attendance + classTest + assignment;
    }
  }

  // Convert percentage to grade point based on policy table
  double get gradePoint {
    // If using direct GPA mode, return the direct GPA value
    if (isDirectGPAMode && directGPA != null) {
      return directGPA!.clamp(0.0, 4.0); // Ensure it's within valid range
    }
    
    // Otherwise calculate from marks/percentage
    final percentage = totalPercentage;
    if (percentage >= 80) return 4.00;
    if (percentage >= 75) return 3.75;
    if (percentage >= 70) return 3.50;
    if (percentage >= 65) return 3.25;
    if (percentage >= 60) return 3.00;
    if (percentage >= 55) return 2.75;
    if (percentage >= 50) return 2.50;
    if (percentage >= 45) return 2.25;
    return 0.00; // F grade for <45%
  }

  // Get letter grade based on percentage or direct GPA
  String get letterGrade {
    // For direct GPA mode, calculate letter grade from GPA
    if (isDirectGPAMode && directGPA != null) {
      final gpa = directGPA!;
      if (gpa >= 4.0) return 'A+';
      if (gpa >= 3.75) return 'A';
      if (gpa >= 3.50) return 'A-';
      if (gpa >= 3.25) return 'B+';
      if (gpa >= 3.00) return 'B';
      if (gpa >= 2.75) return 'B-';
      if (gpa >= 2.50) return 'C+';
      if (gpa >= 2.25) return 'C';
      if (gpa >= 2.00) return 'D';
      return 'F';
    }
    
    // For detailed marks mode, use percentage
    final percentage = totalPercentage;
    if (percentage >= 80) return 'A+';
    if (percentage >= 75) return 'A';
    if (percentage >= 70) return 'A-';
    if (percentage >= 65) return 'B+';
    if (percentage >= 60) return 'B';
    if (percentage >= 55) return 'B-';
    if (percentage >= 50) return 'C+';
    if (percentage >= 45) return 'C';
    return 'F';
  }
}

// Lightweight model to hold letter grade and assessment text
class GradeInfo {
  final String letter;
  final String assessment;
  const GradeInfo(this.letter, this.assessment);
}

class GpaCalculatorScreen extends StatefulWidget {
  final Client client;
  const GpaCalculatorScreen({super.key, required this.client});

  @override
  _GpaCalculatorScreenState createState() => _GpaCalculatorScreenState();
}

class _GpaCalculatorScreenState extends State<GpaCalculatorScreen> {
  late final Databases databases;
  late final Account account;
  String? _currentUserId;
  bool _isLoading = true;
  static const Color _primary = Color(0xFF56b85a); // keep the light green

  List<Course> courses = [];
  final List<double> creditOptions = [1.0, 1.5, 2.0, 3.0];
  double _calculatedCgpa = 0.0;
  bool _showOverallCGPA = false; // New flag to control CGPA visibility
  bool _showAllCourseGPAs = false; // New flag to control all course GPAs visibility
  bool _isQuickGPAMode = false; // Toggle between marks input and direct GPA input

  final String databaseId = '68aa187c00265475d0d5'; // Replace with your Database ID
  final String collectionId = '68aa1f0e00293bccae1d'; // Replace with your Courses Collection ID

  @override
  void initState() {
    super.initState();
    databases = Databases(widget.client);
    account = Account(widget.client);
    _loadCourses();
  }

  Future<void> _loadCourses() async {
    try {
      final user = await account.get();
      _currentUserId = user.$id;

      final result = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: collectionId,
        queries: [Query.equal('userId', _currentUserId)],
      );

      setState(() {
        courses = result.documents
            .map((doc) => Course.fromMap(doc.data, doc.$id))
            .toList();
        if (courses.isEmpty) {
          // Start with only one empty course by default
          courses.add(Course());
        }
        _isLoading = false;
      });
      _calculateCgpa(showResult: false);
    } on AppwriteException catch (e) {
      print(e.message);
      setState(() {
        _isLoading = false;
        // Start with only one empty course on error
        courses.add(Course());
      });
    }
  }

  // Grade mapping function at class level
  GradeInfo _gradeFor(double cgpa) {
    if (cgpa >= 4.0) return const GradeInfo('A+', 'Outstanding');
    if (cgpa >= 3.75) return const GradeInfo('A', 'Excellent');
    if (cgpa >= 3.50) return const GradeInfo('A-', 'Very Good');
    if (cgpa >= 3.25) return const GradeInfo('B+', 'Good');
    if (cgpa >= 3.00) return const GradeInfo('B', 'Average');
    if (cgpa >= 2.75) return const GradeInfo('B-', 'Below Average');
    if (cgpa >= 2.50) return const GradeInfo('C+', 'Poor');
    if (cgpa >= 2.25) return const GradeInfo('C', 'Very Poor');
    if (cgpa >= 2.00) return const GradeInfo('D', 'Pass');
    return const GradeInfo('F', 'Fail');
  }

  void _showScaleSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        final rows = const [
          ['80-100%', 'A+', '4.00', 'Outstanding'],
          ['75-79%', 'A', '3.75', 'Excellent'],
          ['70-74%', 'A-', '3.50', 'Very Good'],
          ['65-69%', 'B+', '3.25', 'Good'],
          ['60-64%', 'B', '3.00', 'Average'],
          ['55-59%', 'B-', '2.75', 'Below Average'],
          ['50-54%', 'C+', '2.50', 'Poor'],
          ['45-49%', 'C', '2.25', 'Very Poor'],
          ['<45%', 'F', '0.00', 'Fail'],
        ];
        return SafeArea(
          child: FractionallySizedBox(
            heightFactor: 0.85,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                children: [
                  Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(2))),
                  const SizedBox(height: 12),
                  const Text('Grade Scale & Mark Distribution', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 16),
                  
                  // Mark distribution
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Mark Distribution (Total: 100%)', style: TextStyle(fontWeight: FontWeight.bold)),
                        SizedBox(height: 8),
                        Text('Regular Courses (3 Credits):', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.blue)),
                        Text('• Midterm: 0-20 marks (20%)'),
                        Text('• Final Exam: 0-30 marks (30%)'),
                        Text('• Attendance: 0-10 marks (10%)'),
                        Text('• Class Test: 0-15 marks (15%)'),
                        Text('• Assignment/Presentation: 0-25 marks (25%)'),
                        SizedBox(height: 8),
                        Text('Lab Courses (1 Credit):', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.deepOrange)),
                        Text('• Attendance: 0-10 marks (10%)'),
                        Text('• Performance: 0-10 marks (10%)'),
                        Text('• Lab Report: 0-20 marks (20%)'),
                        Text('• Lab Project: 0-20 marks (20%)'),
                        Text('• Final Examination: 0-40 marks (40%)'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  Expanded(
                    child: SingleChildScrollView(
                      child: DataTable(
                        headingTextStyle: TextStyle(fontWeight: FontWeight.bold, color: _primary),
                        columns: const [
                          DataColumn(label: Text('Percentage')),
                          DataColumn(label: Text('Grade')),
                          DataColumn(label: Text('Point')),
                          DataColumn(label: Text('Assessment')),
                        ],
                        rows: [
                          for (final r in rows)
                            DataRow(cells: [
                              DataCell(Text(r[0])),
                              DataCell(Text(r[1])),
                              DataCell(Text(r[2])),
                              DataCell(Text(r[3])),
                            ]),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _saveCourse(Course course) async {
    if (_currentUserId == null) return;

    final data = {
      'userId': _currentUserId,
      'courseName': course.courseName,
      'credit': course.credit,
      'midterm': course.midterm,
      'finalExam': course.finalExam,
      'attendance': course.attendance,
      'classTest': course.classTest,
      'assignment': course.assignment,
      'performance': course.performance,
      'labReport': course.labReport,
      'labProject': course.labProject,
      'directGPA': course.directGPA,
      'isDirectGPAMode': course.isDirectGPAMode,
      'showInDisplay': course.showInDisplay,
    };

    try {
      if (course.documentId == null) {
        // Create new document
        final doc = await databases.createDocument(
          databaseId: databaseId,
          collectionId: collectionId,
          documentId: ID.unique(),
          data: data,
        );
        setState(() {
          course.documentId = doc.$id;
        });
      } else {
        // Update existing document
        await databases.updateDocument(
          databaseId: databaseId,
          collectionId: collectionId,
          documentId: course.documentId!,
          data: data,
        );
      }
    } on AppwriteException catch (e) {
      print(e.message);
    }
  }
  
  Future<void> _deleteCourse(Course course) async {
    if (course.documentId == null) return;
    try {
      await databases.deleteDocument(
        databaseId: databaseId,
        collectionId: collectionId,
        documentId: course.documentId!,
      );
    } on AppwriteException catch (e) {
      print(e.message);
    }
  }


  void _addCourse() {
    setState(() {
      courses.add(Course());
      _showOverallCGPA = false;
    });
  }

  void _removeCourse(int index) {
    final courseToRemove = courses[index];
    setState(() {
      courses.removeAt(index);
      _showOverallCGPA = false;
    });
    _deleteCourse(courseToRemove);
    _calculateCgpa(showResult: false);
  }

  void _calculateCgpa({bool showResult = true}) {
    double totalCredits = 0;
    double totalGradePoints = 0;

    for (var course in courses) {
      totalGradePoints += course.gradePoint * course.credit;
      totalCredits += course.credit;
    }

    setState(() {
      _calculatedCgpa = totalCredits == 0 ? 0.0 : totalGradePoints / totalCredits;
    });

    if (showResult) {
      _showResultSheet();
    }
  }

  void _showResultSheet() {
    final cg = _calculatedCgpa;
    final GradeInfo info = _gradeFor(cg);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: FractionallySizedBox(
            heightFactor: 0.7,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                children: [
                  Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(2))),
                  const SizedBox(height: 12),
                  const Text('Your CGPA Result', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 20),
                  
                  // Main CGPA display
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: _primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _primary.withOpacity(0.3)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.school, color: _primary, size: 32),
                            const SizedBox(width: 12),
                            Text(cg.toStringAsFixed(2), style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800, color: _primary)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text('Grade: ${info.letter}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                        Text(info.assessment, style: TextStyle(fontSize: 16, color: Colors.grey[600])),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: 20),
                  const Text('Course Breakdown:', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  
                  // Course breakdown header
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: _primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(flex: 3, child: Text('Course', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _primary))),
                        Expanded(flex: 2, child: Text('Marks', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _primary), textAlign: TextAlign.center)),
                        Expanded(flex: 1, child: Text('Grade', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _primary), textAlign: TextAlign.center)),
                        Expanded(flex: 2, child: Text('GPA', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _primary), textAlign: TextAlign.center)),
                        Expanded(flex: 1, child: Text('Credit', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _primary), textAlign: TextAlign.center)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  
                  // Course breakdown data
                  Expanded(
                    child: ListView.builder(
                      itemCount: courses.length,
                      itemBuilder: (context, index) {
                        final course = courses[index];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3, 
                                child: Text(
                                  course.courseName.isEmpty ? 'Course ${index + 1}' : course.courseName, 
                                  style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                                  overflow: TextOverflow.ellipsis,
                                )
                              ),
                              Expanded(
                                flex: 2, 
                                child: Text(
                                  course.isDirectGPAMode ? 'Direct GPA' : '${course.totalPercentage.toStringAsFixed(1)}%', 
                                  style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                                  textAlign: TextAlign.center,
                                )
                              ),
                              Expanded(
                                flex: 1, 
                                child: Text(
                                  course.letterGrade, 
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: (course.isDirectGPAMode ? 
                                      (course.directGPA != null && course.directGPA! >= 2.0) : 
                                      (course.totalPercentage >= 45)) ? _primary : Colors.red,
                                    fontSize: 13,
                                  ),
                                  textAlign: TextAlign.center,
                                )
                              ),
                              Expanded(
                                flex: 2, 
                                child: Text(
                                  '${course.gradePoint.toStringAsFixed(2)} GP', 
                                  style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                                  textAlign: TextAlign.center,
                                )
                              ),
                              Expanded(
                                flex: 1, 
                                child: Text(
                                  '${course.credit.toString()} Cr', 
                                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                                  textAlign: TextAlign.center,
                                )
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  
                  // PDF generation button (only show when CGPA is calculated)
                  if (_showOverallCGPA) ...[
                    const SizedBox(height: 16),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.deepOrange.shade400,
                            Colors.deepOrange.shade600,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.deepOrange.withOpacity(0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ElevatedButton(
                        onPressed: _generateCGPAPDF,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          minimumSize: const Size(double.infinity, 50),
                          elevation: 0,
                          shadowColor: Colors.transparent,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [
                            Icon(Icons.picture_as_pdf, size: 20),
                            SizedBox(width: 8),
                            Text(
                              'Generate PDF Report',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text(
          'CGPA Calculator',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        backgroundColor: _primary,
        elevation: 0,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline, color: Colors.white),
            onPressed: _showScaleSheet,
            tooltip: 'Grade Scale',
          ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: _primary),
                  const SizedBox(height: 16),
                  Text(
                    'Loading your courses...',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.grey[600],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                // Header section - Shows individual course GPAs or overall CGPA after calculation
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        _primary,
                        _primary.withOpacity(0.7),
                        _primary.withOpacity(0.9),
                      ],
                    ),
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(30),
                      bottomRight: Radius.circular(30),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: _primary.withOpacity(0.3),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
                  child: Column(
                    children: [
                      if (!_showOverallCGPA) ...[
                        // Show individual course GPAs before calculation
                        Row(
                          children: [
                            const Icon(
                              Icons.school_outlined,
                              color: Colors.white,
                              size: 28,
                            ),
                            const SizedBox(width: 12),
                            const Text(
                              'Course GPAs',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (courses.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.3),
                                width: 1,
                              ),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.add_circle_outline,
                                  color: Colors.white70,
                                  size: 24,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Add courses to see their GPAs',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          Column(
                            children: [
                              // Show only completed courses with GPAs (compact view)
                              if (!_showAllCourseGPAs) ...[
                                // Show only the most recent course with GPA
                                Builder(
                                  builder: (context) {
                                    final completedCourses = courses.where((course) => 
                                      (course.courseName.isNotEmpty || course.showInDisplay) && 
                                      (course.isDirectGPAMode ? course.directGPA != null : course.totalPercentage > 0)
                                    ).toList();
                                    
                                    if (completedCourses.isEmpty) {
                                      return Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withOpacity(0.2),
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: Colors.white.withOpacity(0.3),
                                            width: 1,
                                          ),
                                        ),
                                        child: const Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.pending_actions,
                                              color: Colors.white70,
                                              size: 18,
                                            ),
                                            SizedBox(width: 6),
                                            Text(
                                              'Complete course details to see GPAs',
                                              style: TextStyle(
                                                color: Colors.white70,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }
                                    
                                    // Show only the last completed course
                                    final lastCourse = completedCourses.last;
                                    final index = courses.indexOf(lastCourse);
                                    
                                    return Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.2),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: Colors.white.withOpacity(0.3),
                                          width: 1,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withOpacity(0.1),
                                            blurRadius: 6,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 26,
                                            height: 26,
                                            decoration: BoxDecoration(
                                              color: Colors.white.withOpacity(0.3),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Center(
                                              child: Text(
                                                '${index + 1}',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                'Course ${index + 1}',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              Row(
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                    decoration: BoxDecoration(
                                                      color: lastCourse.credit == 1.0 ? Colors.deepOrange.withOpacity(0.3) : Colors.blue.withOpacity(0.3),
                                                      borderRadius: BorderRadius.circular(6),
                                                      border: Border.all(
                                                        color: lastCourse.credit == 1.0 ? Colors.deepOrange.shade200 : Colors.blue.shade200,
                                                        width: 1,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      lastCourse.credit == 1.0 ? 'LAB' : 'REG',
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 9,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    'GPA: ${lastCourse.gradePoint.toStringAsFixed(2)}',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 15,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                                
                                // "See All" button when there are multiple completed courses
                                Builder(
                                  builder: (context) {
                                    final completedCourses = courses.where((course) => 
                                      (course.courseName.isNotEmpty || course.showInDisplay) && 
                                      (course.isDirectGPAMode ? course.directGPA != null : course.totalPercentage > 0)
                                    ).toList();
                                    
                                    if (completedCourses.length > 1) {
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 12),
                                        child: GestureDetector(
                                          onTap: () {
                                            setState(() {
                                              _showAllCourseGPAs = true;
                                            });
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withOpacity(0.2),
                                              borderRadius: BorderRadius.circular(20),
                                              border: Border.all(
                                                color: Colors.white.withOpacity(0.3),
                                                width: 1,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.visibility,
                                                  color: Colors.white70,
                                                  size: 16,
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  'See All (${completedCourses.length})',
                                                  style: const TextStyle(
                                                    color: Colors.white70,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    }
                                    return const SizedBox.shrink();
                                  },
                                ),
                              ] else ...[
                                // Show all completed courses
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: MediaQuery.of(context).size.height * 0.35,
                                  ),
                                  child: SingleChildScrollView(
                                    child: Wrap(
                                      spacing: 12,
                                      runSpacing: 12,
                                      children: courses.asMap().entries.where((entry) {
                                        final course = entry.value;
                                        return (course.courseName.isNotEmpty || course.showInDisplay) && 
                                               (course.isDirectGPAMode ? course.directGPA != null : course.totalPercentage > 0);
                                      }).map((entry) {
                                        int index = entry.key;
                                        Course course = entry.value;
                                        return Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withOpacity(0.2),
                                            borderRadius: BorderRadius.circular(18),
                                            border: Border.all(
                                              color: Colors.white.withOpacity(0.3),
                                              width: 1,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black.withOpacity(0.1),
                                                blurRadius: 6,
                                                offset: const Offset(0, 3),
                                              ),
                                            ],
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 26,
                                                height: 26,
                                                decoration: BoxDecoration(
                                                  color: Colors.white.withOpacity(0.3),
                                                  shape: BoxShape.circle,
                                                ),
                                                child: Center(
                                                  child: Text(
                                                    '${index + 1}',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    'Course ${index + 1}',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 13,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                  Row(
                                                    children: [
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                        decoration: BoxDecoration(
                                                          color: course.credit == 1.0 ? Colors.deepOrange.withOpacity(0.3) : Colors.blue.withOpacity(0.3),
                                                          borderRadius: BorderRadius.circular(6),
                                                          border: Border.all(
                                                            color: course.credit == 1.0 ? Colors.deepOrange.shade200 : Colors.blue.shade200,
                                                            width: 1,
                                                          ),
                                                        ),
                                                        child: Text(
                                                          course.credit == 1.0 ? 'LAB' : 'REG',
                                                          style: const TextStyle(
                                                            color: Colors.white,
                                                            fontSize: 9,
                                                            fontWeight: FontWeight.bold,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Text(
                                                        'GPA: ${course.gradePoint.toStringAsFixed(2)}',
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 15,
                                                          fontWeight: FontWeight.bold,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ),
                                
                                // "Hide" button
                                Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        _showAllCourseGPAs = false;
                                      });
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.2),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: Colors.white.withOpacity(0.3),
                                          width: 1,
                                        ),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.visibility_off,
                                            color: Colors.white70,
                                            size: 16,
                                          ),
                                          SizedBox(width: 6),
                                          Text(
                                            'Hide All',
                                            style: TextStyle(
                                              color: Colors.white70,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                      ] else ...[
                        // Show overall CGPA after calculation with animation
                        TweenAnimationBuilder<double>(
                          duration: const Duration(milliseconds: 800),
                          tween: Tween(begin: 0.0, end: 1.0),
                          builder: (context, value, child) {
                            return Transform.scale(
                              scale: value,
                              child: Opacity(
                                opacity: value,
                                child: Column(
                                  children: [
                                    const Text(
                                      'Your Current CGPA',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(
                                          Icons.school_outlined,
                                          color: Colors.white,
                                          size: 32,
                                        ),
                                        const SizedBox(width: 12),
                                        Text(
                                          _calculatedCgpa.toStringAsFixed(2),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 36,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      _gradeFor(_calculatedCgpa).letter,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _showOverallCGPA = false;
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.3),
                                width: 1,
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.visibility_off_outlined,
                                  color: Colors.white70,
                                  size: 16,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Hide Overall CGPA',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                
                // Courses section
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Mode Toggle Section
                        Container(
                          margin: const EdgeInsets.only(bottom: 20),
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(15),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.08),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _isQuickGPAMode = false;
                                      _showOverallCGPA = false;
                                      // Convert all courses to detailed marks mode
                                      for (var course in courses) {
                                        course.isDirectGPAMode = false;
                                        course.directGPA = null;
                                      }
                                    });
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                                    decoration: BoxDecoration(
                                      color: !_isQuickGPAMode ? _primary : Colors.transparent,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.assignment_outlined,
                                          color: !_isQuickGPAMode ? Colors.white : Colors.grey[600],
                                          size: 20,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Detailed Marks',
                                          style: TextStyle(
                                            color: !_isQuickGPAMode ? Colors.white : Colors.grey[600],
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _isQuickGPAMode = true;
                                      _showOverallCGPA = false;
                                      // Convert all courses to quick GPA mode
                                      for (var course in courses) {
                                        course.isDirectGPAMode = true;
                                        if (course.directGPA == null || course.directGPA == 0.0) {
                                          course.directGPA = course.gradePoint > 0 ? course.gradePoint : 0.0;
                                        }
                                      }
                                    });
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                                    decoration: BoxDecoration(
                                      color: _isQuickGPAMode ? _primary : Colors.transparent,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.speed,
                                          color: _isQuickGPAMode ? Colors.white : Colors.grey[600],
                                          size: 20,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Quick GPA',
                                          style: TextStyle(
                                            color: _isQuickGPAMode ? Colors.white : Colors.grey[600],
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Your Courses',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey[800],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: _primary.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '${courses.length} courses',
                                style: TextStyle(
                                  color: _primary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        
                        ...courses.asMap().entries.map((entry) {
                          int index = entry.key;
                          Course course = entry.value;
                          return _isQuickGPAMode 
                              ? _buildQuickGPACourseCard(index, course)
                              : _buildModernCourseCard(index, course);
                        }).toList(),
                        
                        const SizedBox(height: 20),
                        
                        // Action buttons
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildModernActionButton(
                              icon: Icons.add_circle_outline,
                              label: 'Add Course',
                              onTap: _addCourse,
                              isPrimary: true,
                            ),
                            const SizedBox(width: 16),
                            _buildModernActionButton(
                              icon: Icons.remove_circle_outline,
                              label: 'Remove',
                              onTap: courses.isNotEmpty ? () => _removeCourse(courses.length - 1) : null,
                              isPrimary: false,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                
                // Calculate and PDF buttons
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 10,
                        offset: const Offset(0, -5),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      // Calculate button
                      ElevatedButton(
                        onPressed: () {
                          _calculateCgpa(showResult: true);
                          setState(() {
                            _showOverallCGPA = true;
                          });
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                          minimumSize: const Size(double.infinity, 60),
                          elevation: 8,
                          shadowColor: _primary.withOpacity(0.4),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _showOverallCGPA ? Icons.refresh_outlined : Icons.calculate_outlined, 
                              size: 24
                            ),
                            const SizedBox(width: 12),
                            Text(
                              _showOverallCGPA ? 'Recalculate CGPA' : 'Calculate CGPA',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildModernCourseCard(int index, Course course) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          // Course header
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  _primary.withOpacity(0.1),
                  _primary.withOpacity(0.05),
                ],
              ),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          // Edit icon on the left
                          Container(
                            padding: const EdgeInsets.all(4),
                            margin: const EdgeInsets.only(right: 8),
                            child: Icon(
                              Icons.edit_outlined,
                              color: _primary.withOpacity(0.7),
                              size: 20,
                            ),
                          ),
                          // Smaller course name field
                          Expanded(
                            flex: 2, // Make it take less space
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.grey.shade50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Colors.grey.shade300,
                                  width: 1,
                                ),
                              ),
                              child: TextFormField(
                                initialValue: course.courseName.isEmpty ? 'Course ${index + 1}' : course.courseName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: _primary,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Enter course name',
                                  hintStyle: TextStyle(
                                    color: Colors.grey[500],
                                    fontSize: 14,
                                    fontWeight: FontWeight.normal,
                                  ),
                                  prefixIcon: Icon(
                                    Icons.book_outlined,
                                    color: _primary.withOpacity(0.6),
                                    size: 18,
                                  ),
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                  isDense: true,
                                ),
                                onChanged: (value) {
                                  setState(() {
                                    course.courseName = value.trim();
                                    _showOverallCGPA = false;
                                  });
                                  _saveCourse(course);
                                },
                              ),
                            ),
                          ),
                          // Spacer to push content to the left
                          const Expanded(
                            flex: 1,
                            child: SizedBox(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Credit Hours: ${course.credit}',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: course.totalPercentage >= 45 ? _primary : Colors.red,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${course.totalPercentage.toStringAsFixed(1)}%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        course.letterGrade,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () => _removeCourse(index),
                  tooltip: 'Remove course',
                ),
              ],
            ),
          ),
          
          // Course content
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Credit selection
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Credit Hours',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey[800],
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        border: Border.all(color: _primary.withOpacity(0.3)),
                        borderRadius: BorderRadius.circular(12),
                        color: _primary.withOpacity(0.05),
                      ),
                      child: DropdownButton<double>(
                        value: course.credit,
                        underline: const SizedBox(),
                        style: TextStyle(
                          color: _primary,
                          fontWeight: FontWeight.w600,
                        ),
                        items: creditOptions.map((credit) => 
                          DropdownMenuItem(
                            value: credit, 
                            child: Text(credit.toString())
                          )
                        ).toList(),
                        onChanged: (value) {
                          setState(() {
                            double oldCredit = course.credit;
                            course.credit = value!;
                            _showOverallCGPA = false;
                            
                            // Reset fields when switching between lab and regular courses
                            if ((oldCredit == 1.0 && value != 1.0) || (oldCredit != 1.0 && value == 1.0)) {
                              // Reset all marks when switching course type
                              course.midterm = 0.0;
                              course.finalExam = 0.0;
                              course.attendance = 0.0;
                              course.classTest = 0.0;
                              course.assignment = 0.0;
                              course.performance = 0.0;
                              course.labReport = 0.0;
                              course.labProject = 0.0;
                            }
                          });
                          _saveCourse(course);
                          _calculateCgpa(showResult: false);
                        },
                      ),
                    ),
                  ],
                ),
                
                const SizedBox(height: 20),
                
                Text(
                  'Enter Your Marks',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[800],
                  ),
                ),
                
                const SizedBox(height: 16),
                
                // Marks input fields - Different for lab vs regular courses
                if (course.credit == 1.0) ...[
                  // Lab Course Fields (1 credit)
                  Text(
                    'Lab Course Assessment (Total: 100%)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.deepOrange[700],
                    ),
                  ),
                  const SizedBox(height: 12),
                  
                  Row(
                    children: [
                      Expanded(
                        child: _buildModernMarkField(
                          'Attendance',
                          'Out of 10 (10%)',
                          course.attendance,
                          10,
                          Icons.people_outline,
                          (value) {
                            setState(() {
                              course.attendance = value;
                              _showOverallCGPA = false;
                            });
                            _saveCourse(course);
                            _calculateCgpa(showResult: false);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildModernMarkField(
                          'Performance',
                          'Out of 10 (10%)',
                          course.performance,
                          10,
                          Icons.trending_up_outlined,
                          (value) {
                            setState(() {
                              course.performance = value;
                              _showOverallCGPA = false;
                            });
                            _saveCourse(course);
                            _calculateCgpa(showResult: false);
                          },
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 12),
                  
                  Row(
                    children: [
                      Expanded(
                        child: _buildModernMarkField(
                          'Lab Report',
                          'Out of 20 (20%)',
                          course.labReport,
                          20,
                          Icons.article_outlined,
                          (value) {
                            setState(() {
                              course.labReport = value;
                              _showOverallCGPA = false;
                            });
                            _saveCourse(course);
                            _calculateCgpa(showResult: false);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildModernMarkField(
                          'Lab Project',
                          'Out of 20 (20%)',
                          course.labProject,
                          20,
                          Icons.science_outlined,
                          (value) {
                            setState(() {
                              course.labProject = value;
                              _showOverallCGPA = false;
                            });
                            _saveCourse(course);
                            _calculateCgpa(showResult: false);
                          },
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 12),
                  
                  _buildModernMarkField(
                    'Final Examination',
                    'Out of 40 (40%)',
                    course.finalExam,
                    40,
                    Icons.assignment_outlined,
                    (value) {
                      setState(() {
                        course.finalExam = value;
                        _showOverallCGPA = false;
                      });
                      _saveCourse(course);
                      _calculateCgpa(showResult: false);
                    },
                  ),
                  
                  // Show in summary button for lab courses
                  const SizedBox(height: 16),
                  Center(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        setState(() {
                          course.showInDisplay = !course.showInDisplay;
                          _showOverallCGPA = false;
                        });
                        _saveCourse(course);
                      },
                      icon: Icon(
                        course.showInDisplay 
                          ? Icons.visibility_off 
                          : Icons.visibility,
                        size: 16,
                      ),
                      label: Text(
                        course.showInDisplay 
                          ? 'Hide from Summary' 
                          : 'Show in Summary',
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: course.showInDisplay 
                          ? Colors.orange.shade100 
                          : Colors.deepOrange.withOpacity(0.1),
                        foregroundColor: course.showInDisplay 
                          ? Colors.orange.shade700 
                          : Colors.deepOrange.shade700,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                            color: course.showInDisplay 
                              ? Colors.orange.shade300 
                              : Colors.deepOrange.withOpacity(0.3),
                            width: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ] else ...[
                  // Regular Course Fields (3 credits)
                  Text(
                    'Regular Course Assessment (Total: 100%)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: _primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  
                  _buildModernMarkField(
                    'Midterm Exam',
                    'Out of 20 (20%)',
                    course.midterm,
                    20,
                    Icons.edit_outlined,
                    (value) {
                      setState(() {
                        course.midterm = value;
                        _showOverallCGPA = false;
                      });
                      _saveCourse(course);
                      _calculateCgpa(showResult: false);
                    },
                  ),
                  
                  const SizedBox(height: 12),
                  
                  _buildModernMarkField(
                    'Final Exam',
                    'Out of 30 (30%)',
                    course.finalExam,
                    30,
                    Icons.assignment_outlined,
                    (value) {
                      setState(() {
                        course.finalExam = value;
                        _showOverallCGPA = false;
                      });
                      _saveCourse(course);
                      _calculateCgpa(showResult: false);
                    },
                  ),
                  
                  const SizedBox(height: 12),
                  
                  Row(
                    children: [
                      Expanded(
                        child: _buildModernMarkField(
                          'Attendance',
                          'Out of 10 (10%)',
                          course.attendance,
                          10,
                          Icons.people_outline,
                          (value) {
                            setState(() {
                              course.attendance = value;
                              _showOverallCGPA = false;
                            });
                            _saveCourse(course);
                            _calculateCgpa(showResult: false);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildModernMarkField(
                          'Class Test',
                          'Out of 15 (15%)',
                          course.classTest,
                          15,
                          Icons.quiz_outlined,
                          (value) {
                            setState(() {
                              course.classTest = value;
                              _showOverallCGPA = false;
                            });
                            _saveCourse(course);
                            _calculateCgpa(showResult: false);
                          },
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 12),
                  
                  _buildModernMarkField(
                    'Assignment/Presentation',
                    'Out of 25 (25%)',
                    course.assignment,
                    25,
                    Icons.assignment_turned_in_outlined,
                    (value) {
                      setState(() {
                        course.assignment = value;
                        _showOverallCGPA = false;
                      });
                      _saveCourse(course);
                      _calculateCgpa(showResult: false);
                    },
                  ),
                  
                  // Show in summary button
                  const SizedBox(height: 16),
                  Center(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        setState(() {
                          course.showInDisplay = !course.showInDisplay;
                          _showOverallCGPA = false;
                        });
                        _saveCourse(course);
                      },
                      icon: Icon(
                        course.showInDisplay 
                          ? Icons.visibility_off 
                          : Icons.visibility,
                        size: 16,
                      ),
                      label: Text(
                        course.showInDisplay 
                          ? 'Hide from Summary' 
                          : 'Show in Summary',
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: course.showInDisplay 
                          ? Colors.orange.shade100 
                          : _primary.withOpacity(0.1),
                        foregroundColor: course.showInDisplay 
                          ? Colors.orange.shade700 
                          : _primary,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                            color: course.showInDisplay 
                              ? Colors.orange.shade300 
                              : _primary.withOpacity(0.3),
                            width: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernMarkField(
    String label,
    String hint,
    double value,
    double max,
    IconData icon,
    Function(double) onChanged,
  ) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: _primary.withOpacity(0.2)),
        borderRadius: BorderRadius.circular(12),
        color: Colors.grey[50],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: _primary),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[800],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextFormField(
              initialValue: value == 0.0 ? '' : value.toString(),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _primary,
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(
                  color: Colors.grey[400],
                  fontSize: 14,
                ),
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (text) {
                final newValue = double.tryParse(text) ?? 0.0;
                if (newValue >= 0 && newValue <= max) {
                  setState(() {
                    _showOverallCGPA = false;
                    onChanged(newValue);
                  });
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickGPACourseCard(int index, Course course) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          // Course header
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  _primary.withOpacity(0.1),
                  _primary.withOpacity(0.05),
                ],
              ),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          // Edit icon on the left
                          Container(
                            padding: const EdgeInsets.all(4),
                            margin: const EdgeInsets.only(right: 8),
                            child: Icon(
                              Icons.speed,
                              color: _primary.withOpacity(0.7),
                              size: 20,
                            ),
                          ),
                          // Course name field
                          Expanded(
                            flex: 2,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.grey.shade50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Colors.grey.shade300,
                                  width: 1,
                                ),
                              ),
                              child: TextFormField(
                                initialValue: course.courseName.isEmpty ? 'Course ${index + 1}' : course.courseName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: _primary,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Enter course name',
                                  hintStyle: TextStyle(
                                    color: Colors.grey[500],
                                    fontSize: 14,
                                    fontWeight: FontWeight.normal,
                                  ),
                                  prefixIcon: Icon(
                                    Icons.book_outlined,
                                    color: _primary.withOpacity(0.6),
                                    size: 18,
                                  ),
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                  isDense: true,
                                ),
                                onChanged: (value) {
                                  setState(() {
                                    course.courseName = value.trim();
                                    _showOverallCGPA = false;
                                  });
                                  _saveCourse(course);
                                },
                              ),
                            ),
                          ),
                          const Expanded(
                            flex: 1,
                            child: SizedBox(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Credit Hours: ${course.credit}',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: course.directGPA != null && course.directGPA! > 0 ? _primary : Colors.grey,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'GPA: ${(course.directGPA ?? 0.0).toStringAsFixed(2)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        course.letterGrade,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () => _removeCourse(index),
                  tooltip: 'Remove course',
                ),
              ],
            ),
          ),
          
          // Course content - Quick GPA input
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Credit selection
                Row(
                  children: [
                    Icon(Icons.school_outlined, color: _primary, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Credit Hours',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[800],
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: _primary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _primary.withOpacity(0.3)),
                      ),
                      child: DropdownButton<double>(
                        value: course.credit,
                        underline: const SizedBox(),
                        style: TextStyle(color: _primary, fontWeight: FontWeight.w600),
                        icon: Icon(Icons.arrow_drop_down, color: _primary),
                        items: creditOptions.map((credit) {
                          return DropdownMenuItem(
                            value: credit,
                            child: Text('${credit.toString()} Credits'),
                          );
                        }).toList(),
                        onChanged: (newCredit) {
                          setState(() {
                            course.credit = newCredit!;
                            _showOverallCGPA = false;
                          });
                          _saveCourse(course);
                          _calculateCgpa(showResult: false);
                        },
                      ),
                    ),
                  ],
                ),
                
                const SizedBox(height: 20),
                
                // Direct GPA input
                Text(
                  'Select GPA',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: _primary,
                  ),
                ),
                const SizedBox(height: 12),
                
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: _primary.withOpacity(0.3)),
                    borderRadius: BorderRadius.circular(12),
                    color: _primary.withOpacity(0.05),
                  ),
                  child: DropdownButtonFormField<double>(
                    value: course.directGPA,
                    decoration: InputDecoration(
                      labelText: 'Choose GPA',
                      prefixIcon: Icon(Icons.grade, color: _primary),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    icon: Icon(Icons.arrow_drop_down, color: _primary),
                    style: TextStyle(color: _primary, fontSize: 16, fontWeight: FontWeight.w600),
                    dropdownColor: Colors.white,
                    items: [
                      const DropdownMenuItem<double>(
                        value: null,
                        child: Text('Select GPA', style: TextStyle(color: Colors.grey)),
                      ),
                      const DropdownMenuItem<double>(
                        value: 4.00,
                        child: Text('4.00 (A+)'),
                      ),
                      const DropdownMenuItem<double>(
                        value: 3.75,
                        child: Text('3.75 (A)'),
                      ),
                      const DropdownMenuItem<double>(
                        value: 3.50,
                        child: Text('3.50 (A-)'),
                      ),
                      const DropdownMenuItem<double>(
                        value: 3.25,
                        child: Text('3.25 (B+)'),
                      ),
                      const DropdownMenuItem<double>(
                        value: 3.00,
                        child: Text('3.00 (B)'),
                      ),
                      const DropdownMenuItem<double>(
                        value: 2.75,
                        child: Text('2.75 (B-)'),
                      ),
                      const DropdownMenuItem<double>(
                        value: 2.50,
                        child: Text('2.50 (C+)'),
                      ),
                      const DropdownMenuItem<double>(
                        value: 2.25,
                        child: Text('2.25 (C)'),
                      ),
                      const DropdownMenuItem<double>(
                        value: 2.00,
                        child: Text('2.00 (C-)'),
                      ),
                      const DropdownMenuItem<double>(
                        value: 1.75,
                        child: Text('1.75 (D+)'),
                      ),
                      const DropdownMenuItem<double>(
                        value: 1.50,
                        child: Text('1.50 (D)'),
                      ),
                      const DropdownMenuItem<double>(
                        value: 0.00,
                        child: Text('0.00 (F)'),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        course.directGPA = value;
                        course.isDirectGPAMode = true;
                        _showOverallCGPA = false;
                      });
                      _saveCourse(course);
                      _calculateCgpa(showResult: false);
                    },
                  ),
                ),
                
                // Show in summary button
                const SizedBox(height: 16),
                Center(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      setState(() {
                        course.showInDisplay = !course.showInDisplay;
                        _showOverallCGPA = false;
                      });
                      _saveCourse(course);
                    },
                    icon: Icon(
                      course.showInDisplay 
                        ? Icons.visibility_off 
                        : Icons.visibility,
                      size: 16,
                    ),
                    label: Text(
                      course.showInDisplay 
                        ? 'Hide from Summary' 
                        : 'Show in Summary',
                      style: const TextStyle(fontSize: 12),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: course.showInDisplay 
                        ? Colors.orange.shade100 
                        : _primary.withOpacity(0.1),
                      foregroundColor: course.showInDisplay 
                        ? Colors.orange.shade700 
                        : _primary,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: course.showInDisplay 
                            ? Colors.orange.shade300 
                            : _primary.withOpacity(0.3),
                          width: 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernActionButton({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    required bool isPrimary,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: isPrimary ? _primary : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isPrimary ? _primary : Colors.grey.shade300,
          ),
          boxShadow: [
            BoxShadow(
              color: (isPrimary ? _primary : Colors.grey).withOpacity(0.2),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: isPrimary ? Colors.white : _primary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isPrimary ? Colors.white : _primary,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // PDF Generation Method
  Future<void> _generateCGPAPDF() async {
    try {
      final pdf = pw.Document();
      final DateTime now = DateTime.now();
      final String formattedDate = DateFormat('MMMM dd, yyyy').format(now);
      
      // Filter courses that have valid data
      final validCourses = courses.where((course) => 
        course.isDirectGPAMode ? course.directGPA != null : course.totalPercentage > 0
      ).toList();
      
      final regularCourses = validCourses.where((course) => 
        course.credit > 1.0 && !course.isDirectGPAMode
      ).toList();
      
      final labCourses = validCourses.where((course) => 
        course.credit == 1.0 && !course.isDirectGPAMode
      ).toList();
      
      final quickGPACourses = validCourses.where((course) => 
        course.isDirectGPAMode && course.directGPA != null
      ).toList();
      
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(30),
          build: (pw.Context context) {
            return pw.Column(
              children: [
                // Main content - takes most space but allows footer
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      // Header Section
                      pw.Container(
                        padding: const pw.EdgeInsets.all(20),
                        decoration: pw.BoxDecoration(
                    color: PdfColors.blue50,
                    borderRadius: pw.BorderRadius.circular(10),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'CGPA Report',
                        style: pw.TextStyle(
                          fontSize: 24,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blue800,
                        ),
                      ),
                      pw.SizedBox(height: 10),
                      pw.Text(
                        'Generated on: $formattedDate',
                        style: pw.TextStyle(
                          fontSize: 12,
                          color: PdfColors.grey700,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text(
                        'Includes ${regularCourses.length} Regular Course(s), ${labCourses.length} Lab Course(s), and ${quickGPACourses.length} Quick GPA Course(s)',
                        style: pw.TextStyle(
                          fontSize: 10,
                          color: PdfColors.blue600,
                          fontStyle: pw.FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
                
                pw.SizedBox(height: 30),
                
                // Overall CGPA Section
                pw.Container(
                  padding: const pw.EdgeInsets.all(15),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.blue200, width: 2),
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'Overall CGPA:',
                        style: pw.TextStyle(
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                        decoration: pw.BoxDecoration(
                          color: _getCGPAColor(_calculatedCgpa),
                          borderRadius: pw.BorderRadius.circular(20),
                        ),
                        child: pw.Text(
                          _calculatedCgpa.toStringAsFixed(2),
                          style: pw.TextStyle(
                            fontSize: 18,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                
                pw.SizedBox(height: 30),
                
                // Individual Courses Section
                pw.Text(
                  'Course Details',
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blue800,
                  ),
                ),
                
                pw.SizedBox(height: 15),
                
                // Quick GPA Courses Table (if any)
                if (quickGPACourses.isNotEmpty) ...[
                  pw.Text(
                    'Quick GPA Courses',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.purple600,
                    ),
                  ),
                  pw.SizedBox(height: 8),
                  pw.Table(
                    border: pw.TableBorder.all(color: PdfColors.grey300),
                    columnWidths: {
                      0: const pw.FlexColumnWidth(4),
                      1: const pw.FlexColumnWidth(2),
                      2: const pw.FlexColumnWidth(2),
                      3: const pw.FlexColumnWidth(2),
                    },
                    children: [
                      // Quick GPA Header
                      pw.TableRow(
                        decoration: const pw.BoxDecoration(color: PdfColors.purple100),
                        children: [
                          _buildTableCell('Course Name', isHeader: true),
                          _buildTableCell('Credit Hours', isHeader: true),
                          _buildTableCell('GPA', isHeader: true),
                          _buildTableCell('Letter Grade', isHeader: true),
                        ],
                      ),
                      
                      // Quick GPA Data Rows
                      ...quickGPACourses.map((course) => pw.TableRow(
                        children: [
                          _buildTableCell(course.courseName.isEmpty ? 'Course ${courses.indexOf(course) + 1}' : course.courseName),
                          _buildTableCell('${course.credit}'),
                          _buildTableCell(course.directGPA!.toStringAsFixed(2)),
                          _buildTableCell(course.letterGrade),
                        ],
                      )).toList(),
                    ],
                  ),
                  pw.SizedBox(height: 20),
                ],
                
                // Regular Courses Table (if any)
                if (regularCourses.isNotEmpty) ...[
                  pw.Text(
                    'Regular Courses (3 Credits)',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue600,
                    ),
                  ),
                  pw.SizedBox(height: 8),
                  pw.Table(
                    border: pw.TableBorder.all(color: PdfColors.grey300),
                    columnWidths: {
                      0: const pw.FlexColumnWidth(3),
                      1: const pw.FlexColumnWidth(1.2),
                      2: const pw.FlexColumnWidth(1.2),
                      3: const pw.FlexColumnWidth(1.2),
                      4: const pw.FlexColumnWidth(1.2),
                      5: const pw.FlexColumnWidth(1.2),
                      6: const pw.FlexColumnWidth(1.2),
                      7: const pw.FlexColumnWidth(1.2),
                      8: const pw.FlexColumnWidth(1.2),
                    },
                    children: [
                      // Regular Courses Header
                      pw.TableRow(
                        decoration: const pw.BoxDecoration(color: PdfColors.blue100),
                        children: [
                          _buildTableCell('Course Name', isHeader: true),
                          _buildTableCell('Credit', isHeader: true),
                          _buildTableCell('Midterm\n(20)', isHeader: true),
                          _buildTableCell('Final\n(30)', isHeader: true),
                          _buildTableCell('Attendance\n(10)', isHeader: true),
                          _buildTableCell('Class Test\n(15)', isHeader: true),
                          _buildTableCell('Assignment\n(25)', isHeader: true),
                          _buildTableCell('Total Marks\n(/100)', isHeader: true),
                          _buildTableCell('GPA', isHeader: true),
                        ],
                      ),
                      
                      // Regular Course Data Rows
                      ...regularCourses.map((course) => pw.TableRow(
                        children: [
                          _buildTableCell(course.courseName.isEmpty ? 'Course ${courses.indexOf(course) + 1}' : course.courseName),
                          _buildTableCell(course.credit.toString()),
                          _buildTableCell('${course.midterm}'),
                          _buildTableCell('${course.finalExam}'),
                          _buildTableCell('${course.attendance}'),
                          _buildTableCell('${course.classTest}'),
                          _buildTableCell('${course.assignment}'),
                          _buildTableCell('${course.totalPercentage}'),
                          _buildTableCell(course.gradePoint.toStringAsFixed(2)),
                        ],
                      )).toList(),
                    ],
                  ),
                  pw.SizedBox(height: 20),
                ],
                
                // Lab Courses Table (if any)
                if (labCourses.isNotEmpty) ...[
                  pw.Text(
                    'Lab Courses (1 Credit)',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.deepOrange600,
                    ),
                  ),
                  pw.SizedBox(height: 8),
                  pw.Table(
                    border: pw.TableBorder.all(color: PdfColors.grey300),
                    columnWidths: {
                      0: const pw.FlexColumnWidth(3),
                      1: const pw.FlexColumnWidth(1.2),
                      2: const pw.FlexColumnWidth(1.2),
                      3: const pw.FlexColumnWidth(1.2),
                      4: const pw.FlexColumnWidth(1.5),
                      5: const pw.FlexColumnWidth(1.2),
                      6: const pw.FlexColumnWidth(1.5),
                      7: const pw.FlexColumnWidth(1.2),
                      8: const pw.FlexColumnWidth(1.2),
                    },
                    children: [
                      // Lab Courses Header
                      pw.TableRow(
                        decoration: const pw.BoxDecoration(color: PdfColors.orange100),
                        children: [
                          _buildTableCell('Course Name', isHeader: true),
                          _buildTableCell('Credit', isHeader: true),
                          _buildTableCell('Attendance\n(10)', isHeader: true),
                          _buildTableCell('Performance\n(10)', isHeader: true),
                          _buildTableCell('Lab Report\n(20)', isHeader: true),
                          _buildTableCell('Lab Project\n(20)', isHeader: true),
                          _buildTableCell('Final Exam\n(40)', isHeader: true),
                          _buildTableCell('Total Marks\n(/100)', isHeader: true),
                          _buildTableCell('GPA', isHeader: true),
                        ],
                      ),
                      
                      // Lab Course Data Rows
                      ...labCourses.map((course) => pw.TableRow(
                        children: [
                          _buildTableCell(course.courseName.isEmpty ? 'Course ${courses.indexOf(course) + 1}' : course.courseName),
                          _buildTableCell(course.credit.toString()),
                          _buildTableCell('${course.attendance}'),
                          _buildTableCell('${course.performance}'),
                          _buildTableCell('${course.labReport}'),
                          _buildTableCell('${course.labProject}'),
                          _buildTableCell('${course.finalExam}'),
                          _buildTableCell('${course.totalPercentage}'),
                          _buildTableCell(course.gradePoint.toStringAsFixed(2)),
                        ],
                      )).toList(),
                    ],
                  ),
                  pw.SizedBox(height: 20),
                ],
                
                // Assessment Breakdown Legend (only show if there are detailed courses)
                if (regularCourses.isNotEmpty || labCourses.isNotEmpty) ...[
                  pw.Container(
                    padding: const pw.EdgeInsets.all(15),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.blue50,
                      borderRadius: pw.BorderRadius.circular(8),
                      border: pw.Border.all(color: PdfColors.blue200),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'Assessment Breakdown',
                          style: pw.TextStyle(
                            fontSize: 14,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.blue800,
                          ),
                        ),
                        pw.SizedBox(height: 8),
                        pw.Row(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            // Regular Courses Column
                            if (regularCourses.isNotEmpty)
                              pw.Expanded(
                                child: pw.Column(
                                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                                  children: [
                                    pw.Text(
                                      'Regular Courses (3 Credits)',
                                      style: pw.TextStyle(
                                        fontSize: 12,
                                        fontWeight: pw.FontWeight.bold,
                                        color: PdfColors.blue600,
                                      ),
                                    ),
                                    pw.SizedBox(height: 4),
                                    pw.Text('- Midterm Exam: 20%', style: pw.TextStyle(fontSize: 10)),
                                    pw.Text('- Final Exam: 30%', style: pw.TextStyle(fontSize: 10)),
                                    pw.Text('- Attendance: 10%', style: pw.TextStyle(fontSize: 10)),
                                    pw.Text('- Class Test: 15%', style: pw.TextStyle(fontSize: 10)),
                                    pw.Text('- Assignment: 25%', style: pw.TextStyle(fontSize: 10)),
                                  ],
                                ),
                              ),
                            // Lab Courses Column
                            if (labCourses.isNotEmpty)
                              pw.Expanded(
                                child: pw.Column(
                                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                                  children: [
                                    pw.Text(
                                      'Lab Courses (1 Credit)',
                                      style: pw.TextStyle(
                                        fontSize: 12,
                                        fontWeight: pw.FontWeight.bold,
                                        color: PdfColors.deepOrange600,
                                      ),
                                    ),
                                    pw.SizedBox(height: 4),
                                    pw.Text('- Attendance: 10%', style: pw.TextStyle(fontSize: 10)),
                                    pw.Text('- Performance: 10%', style: pw.TextStyle(fontSize: 10)),
                                    pw.Text('- Lab Report & Project Report: 20%', style: pw.TextStyle(fontSize: 10)),
                                    pw.Text('- Lab Project: 20%', style: pw.TextStyle(fontSize: 10)),
                                    pw.Text('- Final Examination: 40%', style: pw.TextStyle(fontSize: 10)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        if (quickGPACourses.isNotEmpty) ...[
                          pw.SizedBox(height: 8),
                          pw.Text(
                            'Quick GPA Courses: Direct GPA input without detailed marks breakdown',
                            style: pw.TextStyle(
                              fontSize: 10,
                              color: PdfColors.purple600,
                              fontStyle: pw.FontStyle.italic,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 15),
                ],
                
                // Grade Scale Reference
                pw.Container(
                  padding: const pw.EdgeInsets.all(15),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.green50,
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(color: PdfColors.green200),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Grade Scale Reference',
                        style: pw.TextStyle(
                          fontSize: 14,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.green800,
                        ),
                      ),
                      pw.SizedBox(height: 8),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text('A+: 3.75 - 4.00', style: pw.TextStyle(fontSize: 10)),
                              pw.Text('A: 3.50 - 3.74', style: pw.TextStyle(fontSize: 10)),
                              pw.Text('A-: 3.25 - 3.49', style: pw.TextStyle(fontSize: 10)),
                              pw.Text('B+: 3.00 - 3.24', style: pw.TextStyle(fontSize: 10)),
                            ],
                          ),
                          pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text('B: 2.75 - 2.99', style: pw.TextStyle(fontSize: 10)),
                              pw.Text('B-: 2.50 - 2.74', style: pw.TextStyle(fontSize: 10)),
                              pw.Text('C+: 2.25 - 2.49', style: pw.TextStyle(fontSize: 10)),
                              pw.Text('C: 2.00 - 2.24', style: pw.TextStyle(fontSize: 10)),
                            ],
                          ),
                          pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text('C-: 1.75 - 1.99', style: pw.TextStyle(fontSize: 10)),
                              pw.Text('D+: 1.50 - 1.74', style: pw.TextStyle(fontSize: 10)),
                              pw.Text('D: 1.00 - 1.49', style: pw.TextStyle(fontSize: 10)),
                              pw.Text('F: 0.00 - 0.99', style: pw.TextStyle(fontSize: 10)),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                
                pw.SizedBox(height: 30),
                
                // Summary Statistics
                pw.Container(
                  padding: const pw.EdgeInsets.all(15),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey50,
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Summary Statistics',
                        style: pw.TextStyle(
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blue800,
                        ),
                      ),
                      pw.SizedBox(height: 10),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text('Total Courses: ${validCourses.length}'),
                              pw.Text('Regular Courses: ${regularCourses.length}'),
                              pw.Text('Lab Courses: ${labCourses.length}'),
                              pw.Text('Quick GPA Courses: ${quickGPACourses.length}'),
                            ],
                          ),
                          pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text('Total Credit Hours: ${validCourses.fold<double>(0.0, (sum, course) => sum + course.credit).toStringAsFixed(1)}'),
                              pw.Text('Overall Grade: ${_getGrade(_calculatedCgpa)}'),
                              pw.Text('Letter Grade: ${_getLetterGrade(_calculatedCgpa)}'),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                    ],
                  ),
                ),
                
                // Simple footer - outside Expanded
                pw.Container(
                  alignment: pw.Alignment.center,
                  margin: const pw.EdgeInsets.only(top: 20),
                  child: pw.Text(
                    'Generated by Uni Buddy',
                    style: pw.TextStyle(
                      fontSize: 9,
                      color: PdfColors.grey600,
                      fontStyle: pw.FontStyle.italic,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdf.save(),
        name: 'CGPA_Report_${DateFormat('yyyy_MM_dd').format(now)}.pdf',
      );
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PDF generated successfully!')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error generating PDF: $e')),
      );
    }
  }

  // Helper method to build table cells
  pw.Widget _buildTableCell(String text, {bool isHeader = false}) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: isHeader ? 12 : 10,
          fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: isHeader ? PdfColors.blue800 : PdfColors.black,
        ),
        textAlign: pw.TextAlign.center,
      ),
    );
  }

  // Helper method to get CGPA color for PDF
  PdfColor _getCGPAColor(double gpa) {
    if (gpa >= 3.5) return PdfColors.green600;
    if (gpa >= 3.0) return PdfColors.blue600;
    if (gpa >= 2.5) return PdfColors.orange600;
    return PdfColors.red600;
  }

  // Helper method to get grade
  String _getGrade(double gpa) {
    if (gpa >= 3.5) return 'A';
    if (gpa >= 3.0) return 'B+';
    if (gpa >= 2.5) return 'B';
    if (gpa >= 2.0) return 'C+';
    if (gpa >= 1.5) return 'C';
    return 'F';
  }

  // Helper method to get detailed letter grade
  String _getLetterGrade(double gpa) {
    if (gpa >= 3.75) return 'A+';
    if (gpa >= 3.5) return 'A';
    if (gpa >= 3.25) return 'A-';
    if (gpa >= 3.0) return 'B+';
    if (gpa >= 2.75) return 'B';
    if (gpa >= 2.5) return 'B-';
    if (gpa >= 2.25) return 'C+';
    if (gpa >= 2.0) return 'C';
    if (gpa >= 1.75) return 'C-';
    if (gpa >= 1.5) return 'D+';
    if (gpa >= 1.0) return 'D';
    return 'F';
  }

}