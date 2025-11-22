// lib/edit_info_page.dart
import 'dart:io';
import 'dart:ui';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';

class EditInfoPage extends StatefulWidget {
  final Map<String, String> parsed;
  final XFile? photo;
  final String docType; // 'card' | 'pan' | 'document'

  const EditInfoPage({
    super.key,
    required this.parsed,
    required this.photo,
    required this.docType,
  });

  @override
  State<EditInfoPage> createState() => _EditInfoPageState();
}

class _EditInfoPageState extends State<EditInfoPage> {
  late final TextEditingController nameCtrl;
  late final TextEditingController cardNumberCtrl;
  late final TextEditingController expiryCtrl;
  late final TextEditingController panCtrl;
  late final TextEditingController dobCtrl;

  final _formKey = GlobalKey<FormState>();
  late String _currentDocType;

  @override
  void initState() {
    super.initState();
    _currentDocType = widget.docType;

    final p = widget.parsed;
    nameCtrl = TextEditingController(text: p['name'] ?? '');
    cardNumberCtrl = TextEditingController(text: p['card_number'] ?? '');
    expiryCtrl = TextEditingController(text: p['expiry'] ?? '');
    panCtrl = TextEditingController(text: p['pan'] ?? '');
    dobCtrl = TextEditingController(text: p['dob'] ?? '');
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    cardNumberCtrl.dispose();
    expiryCtrl.dispose();
    panCtrl.dispose();
    dobCtrl.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Validation helpers
  // ---------------------------------------------------------------------------

  bool _luhnCheck(String digits) {
    final rev = digits.replaceAll(RegExp(r'\D'), '').split('').reversed.toList();
    if (rev.isEmpty) return false;
    int sum = 0;
    for (int i = 0; i < rev.length; i++) {
      int d = int.tryParse(rev[i]) ?? 0;
      if (i % 2 == 1) {
        d *= 2;
        if (d > 9) d -= 9;
      }
      sum += d;
    }
    return sum % 10 == 0;
  }

  String? _validateCardNumber(String? v) {
    final s = (v ?? '').replaceAll(RegExp(r'\s|-'), '');
    if (s.isEmpty) return 'Enter card number';
    if (s.length < 13 || s.length > 19) {
      return 'Card number length must be 13–19 digits';
    }
    if (!_luhnCheck(s)) return 'Invalid card number (Luhn failed)';
    return null;
  }

  String? _validateExpiry(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return 'Enter expiry (MM/YY)';
    final m = RegExp(r'^(0[1-9]|1[0-2])\/(\d{2})$').firstMatch(s);
    if (m == null) return 'Use MM/YY format';
    return null;
  }

  String? _validatePAN(String? v) {
    final s = (v ?? '').trim().toUpperCase();
    if (s.isEmpty) return 'Enter PAN';
    if (!RegExp(r'^[A-Z]{5}\d{4}[A-Z]$').hasMatch(s)) {
      return 'Invalid PAN format (ABCDE1234F)';
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // UI helpers
  // ---------------------------------------------------------------------------

  Widget _glassContainer({
    required Widget child,
    EdgeInsetsGeometry margin = const EdgeInsets.symmetric(vertical: 12),
  }) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: Colors.white.withOpacity(0.06),
        border: Border.all(
          color: Colors.white.withOpacity(0.12),
          width: 1.2,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: child,
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(String label,
      {String? hint, TextInputType? type}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: Colors.white.withOpacity(0.06),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.15)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.white, width: 1),
      ),
      labelStyle: TextStyle(color: Colors.white.withOpacity(0.7)),
      hintStyle: TextStyle(color: Colors.white.withOpacity(0.45)),
    );
  }

  Widget _sectionTitle(String title, {IconData? icon}) {
    return Row(
      children: [
        if (icon != null) ...[
          Icon(
            icon,
            size: 18,
            color: Colors.white.withOpacity(0.85),
          ),
          const SizedBox(width: 8),
        ],
        Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Header block
  // ---------------------------------------------------------------------------

  Widget _buildHeader() {
    final thumbPath = widget.parsed['__thumb'];
    final fileToShow = widget.photo?.path ?? thumbPath;

    return _glassContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (fileToShow != null && File(fileToShow).existsSync())
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Image.file(
                  File(fileToShow),
                  fit: BoxFit.cover,
                ),
              ),
            )
          else
            Container(
              height: 160,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: Colors.black.withOpacity(0.3),
                border: Border.all(color: Colors.white.withOpacity(0.15)),
              ),
              child: Icon(
                Icons.image_not_supported_outlined,
                color: Colors.white.withOpacity(0.6),
                size: 40,
              ),
            ),
          const SizedBox(height: 14),
          Text(
            'Detected document type',
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withOpacity(0.75),
            ),
          ),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'card', label: Text('Card')),
              ButtonSegment(value: 'pan', label: Text('PAN')),
              ButtonSegment(value: 'document', label: Text('Document')),
            ],
            selected: <String>{_currentDocType},
            onSelectionChanged: (sel) {
              setState(() => _currentDocType = sel.first);
            },
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              padding: MaterialStateProperty.all(
                const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
              ),
              backgroundColor: MaterialStateProperty.resolveWith((states) {
                if (states.contains(MaterialState.selected)) {
                  return Colors.white.withOpacity(0.22);
                }
                return Colors.black.withOpacity(0.4);
              }),
              foregroundColor:
                  MaterialStateProperty.all<Color>(Colors.white),
              side: MaterialStateProperty.resolveWith((states) {
                if (states.contains(MaterialState.selected)) {
                  return BorderSide(
                      color: Colors.white.withOpacity(0.9), width: 1.2);
                }
                return BorderSide(
                  color: Colors.white.withOpacity(0.35),
                  width: 1.0,
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Forms
  // ---------------------------------------------------------------------------

  Widget _buildCardForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Card details', icon: Icons.credit_card_rounded),
        const SizedBox(height: 14),
        TextFormField(
          controller: nameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: _fieldDecoration(
            'Cardholder name',
            hint: 'AS PRINTED ON CARD',
          ),
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: cardNumberCtrl,
          keyboardType: TextInputType.number,
          decoration: _fieldDecoration(
            'Card number',
            hint: '#### #### #### ####',
          ),
          validator: _validateCardNumber,
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: expiryCtrl,
          keyboardType: TextInputType.datetime,
          decoration: _fieldDecoration(
            'Expiry (MM/YY)',
            hint: '09/30',
          ),
          validator: _validateExpiry,
        ),
      ],
    );
  }

  Widget _buildPanForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('PAN details', icon: Icons.badge_rounded),
        const SizedBox(height: 14),
        TextFormField(
          controller: panCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: _fieldDecoration(
            'PAN',
            hint: 'ABCDE1234F',
          ),
          validator: _validatePAN,
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: nameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: _fieldDecoration(
            'Name on PAN',
            hint: 'FULL NAME',
          ),
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: dobCtrl,
          keyboardType: TextInputType.datetime,
          decoration: _fieldDecoration(
            'Date of birth',
            hint: 'DD/MM/YYYY',
          ),
        ),
      ],
    );
  }

  Widget _buildGenericForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Document details', icon: Icons.description_rounded),
        const SizedBox(height: 14),
        TextFormField(
          controller: nameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: _fieldDecoration(
            'Name (optional)',
            hint: 'Person or entity name',
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Save + debug
  // ---------------------------------------------------------------------------

  void _onSave() {
    if (_currentDocType == 'card') {
      if (!_formKey.currentState!.validate()) return;
    } else if (_currentDocType == 'pan') {
      final err = _validatePAN(panCtrl.text);
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err)),
        );
        return;
      }
    }

    final out = <String, String>{
      'docType': _currentDocType,
      'name': nameCtrl.text.trim(),
    };

    if (_currentDocType == 'card') {
      out['card_number'] =
          cardNumberCtrl.text.replaceAll(RegExp(r'\s|-'), '');
      out['expiry'] = expiryCtrl.text.trim();
    } else if (_currentDocType == 'pan') {
      out['pan'] = panCtrl.text.trim().toUpperCase();
      if (dobCtrl.text.trim().isNotEmpty) {
        out['dob'] = dobCtrl.text.trim();
      }
    }

    Navigator.pop(context, out);
  }

  Widget _debugParsedBlock(Map<String, String> p) {
    final entries =
        p.entries.where((e) => e.key != '__thumb' && e.value.isNotEmpty).toList();
    if (entries.isEmpty) return const SizedBox.shrink();

    return _glassContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Recognised data (debug)',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          ...entries.map(
            (e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                '${e.key}: ${e.value}',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    Widget form;
    switch (_currentDocType) {
      case 'card':
        form = _buildCardForm();
        break;
      case 'pan':
        form = _buildPanForm();
        break;
      default:
        form = _buildGenericForm();
    }

    return Scaffold(
      backgroundColor: const Color(0xFF050509),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Review & edit',
          style: TextStyle(
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: _onSave,
            child: const Text(
              'SAVE',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF050509),
              Color(0xFF0A0A10),
              Color(0xFF050509),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(),
                  _glassContainer(
                    child: form,
                  ),
                  _debugParsedBlock(widget.parsed),
                  const SizedBox(height: 110), // space above bottom button
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: ElevatedButton.icon(
            onPressed: _onSave,
            icon: const Icon(Icons.check_rounded),
            label: const Text(
              'Save & continue',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
