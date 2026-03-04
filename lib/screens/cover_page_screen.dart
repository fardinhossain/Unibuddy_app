import 'package:flutter/material.dart';
import '../services/pdf_generator.dart'; // Import the PDF generator service
import 'package:file_selector/file_selector.dart';
import 'dart:typed_data';

class CoverPageScreen extends StatefulWidget {
  const CoverPageScreen({super.key});

  @override
  _CoverPageScreenState createState() => _CoverPageScreenState();
}

class _CoverPageScreenState extends State<CoverPageScreen> {
  // Controllers for all the text fields
  final _assignmentTitleController = TextEditingController();
  final _courseTitleController = TextEditingController();
  final _courseCodeController = TextEditingController();
  final _studentNameController = TextEditingController();
  final _departmentController = TextEditingController();
  final _batchController = TextEditingController();
  final _idController = TextEditingController();
  final _facultyNameController = TextEditingController();
  final _designationController = TextEditingController();
  final _workPlaceController = TextEditingController();
  final _submissionDateController = TextEditingController();
  final _universityNameController = TextEditingController();

  // University logo picked by user
  Uint8List? _universityLogoBytes;
  String _documentType = 'Assignment'; // or 'Lab Report'

  bool _isLoading = false;

  @override
  void dispose() {
    // Dispose all controllers to free up resources
    _assignmentTitleController.dispose();
    _courseTitleController.dispose();
    _courseCodeController.dispose();
    _studentNameController.dispose();
    _departmentController.dispose();
    _batchController.dispose();
    _idController.dispose();
    _facultyNameController.dispose();
    _designationController.dispose();
    _workPlaceController.dispose();
    _submissionDateController.dispose();
    _universityNameController.dispose();
    super.dispose();
  }

  Future<void> _pickUniversityLogo() async {
    final typeGroup = const XTypeGroup(label: 'images', extensions: ['png', 'jpg', 'jpeg', 'webp']);
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    if (file == null) return;
    try {
      final bytes = await file.readAsBytes();
      setState(() {
        _universityLogoBytes = bytes;
      });
    } catch (_) {}
  }

  Future<void> _generateCoverPage() async {
    // Validate required fields
    if (_assignmentTitleController.text.trim().isEmpty ||
        _studentNameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in at least Assignment Title and Student Name')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      // Create a map of the data from the text controllers
      final data = {
        'assignmentTitle': _assignmentTitleController.text.trim(),
        'courseTitle': _courseTitleController.text.trim(),
        'courseCode': _courseCodeController.text.trim(),
        'studentName': _studentNameController.text.trim(),
        'department': _departmentController.text.trim(),
        'batch': _batchController.text.trim(),
        'id': _idController.text.trim(),
        'facultyName': _facultyNameController.text.trim(),
        'designation': _designationController.text.trim(),
        'workPlace': _workPlaceController.text.trim(),
        'submissionDate': _submissionDateController.text.trim(),
        'universityName': _universityNameController.text.trim(),
        'documentType': _documentType,
      };

      // Use the PdfGenerator to create and save the file
      final pdfGenerator = PdfGenerator(
        data: data,
        universityName: _universityNameController.text.trim().isEmpty
            ? null
            : _universityNameController.text.trim(),
        universityLogoBytes: _universityLogoBytes,
        documentType: _documentType,
      );
      await pdfGenerator.generateAndSavePdf();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cover page generated successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error generating cover page: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Define the light green theme colors
    final Color primaryColor = Colors.green.shade700;
    final Color backgroundColor = const Color(0xFFE8F5E9);

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: const Text("Cover Page Generator"),
        backgroundColor: primaryColor,
        elevation: 0,
      ),
      body: Column(
        children: [
          // Decorative curved header
          Container(
            padding: const EdgeInsets.all(16.0),
            width: double.infinity,
            decoration: BoxDecoration(
              color: primaryColor,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(30),
                bottomRight: Radius.circular(30),
              ),
            ),
            child: const Text(
              "Fill in the details below to generate your cover page.",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  // --- University Section ---
                  _buildSectionHeader("University", primaryColor),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Logo picker + preview
                      GestureDetector(
                        onTap: _pickUniversityLogo,
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.grey.shade300),
                            image: _universityLogoBytes != null
                                ? DecorationImage(image: MemoryImage(_universityLogoBytes!), fit: BoxFit.cover)
                                : null,
                          ),
                          child: _universityLogoBytes == null
                              ? const Icon(Icons.add_a_photo, color: Colors.grey)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildTextField(_universityNameController, "University Name"),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Document type
                  Row(
                    children: [
                      const Text('Document Type: '),
                      const SizedBox(width: 8),
                      DropdownButton<String>(
                        value: _documentType,
                        items: const [
                          DropdownMenuItem(value: 'Assignment', child: Text('Assignment')),
                          DropdownMenuItem(value: 'Lab Report', child: Text('Lab Report')),
                        ],
                        onChanged: (v) => setState(() => _documentType = v ?? 'Assignment'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  // --- General Info Section ---
                  _buildSectionHeader("General Info", primaryColor),
                  _buildTextField(_assignmentTitleController, "Assignment Title"),
                  _buildTextField(_courseTitleController, "Course Title"),
                  _buildTextField(_courseCodeController, "Course Code"),
                  const SizedBox(height: 20),

                  // --- Student Info Section ---
                  _buildSectionHeader("Student Info", primaryColor),
                  _buildTextField(_studentNameController, "Name"),
                  _buildTextField(_departmentController, "Department"),
                  _buildTextField(_batchController, "Batch"),
                  _buildTextField(_idController, "ID"),
                  const SizedBox(height: 20),

                  // --- Faculty Info Section ---
                  _buildSectionHeader("Faculty Info", primaryColor),
                  _buildTextField(_facultyNameController, "Name"),
                  _buildTextField(_designationController, "Designation"),
                  _buildTextField(_workPlaceController, "Work Place"),
                  const SizedBox(height: 20),

                  // --- Other Info Section ---
                  _buildSectionHeader("Other Info", primaryColor),
                  _buildTextField(_submissionDateController, "Submission Date"),
                  const SizedBox(height: 30),

                  // --- Generate Button ---
                  if (_isLoading)
                    const Center(child: CircularProgressIndicator())
                  else
                    ElevatedButton(
                      onPressed: _generateCoverPage,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                        minimumSize: const Size(double.infinity, 50),
                      ),
                      child: const Text(
                        "Generate Cover Page",
                        style: TextStyle(fontSize: 18),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Helper widget to build section headers to avoid repetition
  Widget _buildSectionHeader(String title, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  // Helper widget to build styled text fields
  Widget _buildTextField(TextEditingController controller, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
        ),
      ),
    );
  }
}