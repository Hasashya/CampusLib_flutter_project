import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import 'backend_auth.dart';
import 'library_api.dart';
import 'secure_session.dart';

void main() => runApp(const LibraryApp());

const navy = Color(0xFF142B4F);
const sky = Color(0xFF55B8F5);
const paleBlue = Color(0xFFEAF6FF);
const bg = Color(0xFFF4F7FB);

class Book {
  int id;
  int categoryId;
  String title, author, category, isbn, description;
  int quantity, available;
  String? coverFileId;
  String? pdfFileId;
  Uint8List? coverBytes;
  Uint8List? pdfBytes;
  String? pdfName;
  int? pdfSize;

  Book({
    required this.id,
    required this.categoryId,
    required this.title,
    required this.author,
    required this.category,
    required this.isbn,
    required this.description,
    required this.quantity,
    required this.available,
    this.coverFileId,
    this.pdfFileId,
    this.coverBytes,
    this.pdfBytes,
    this.pdfName,
    this.pdfSize,
  });
}

class Loan {
  int id, bookId;
  String borrower, email;
  String status;
  DateTime borrowed, due;
  DateTime? returned;
  final bool overdue;

  Loan({
    required this.id,
    required this.bookId,
    required this.borrower,
    required this.email,
    required this.status,
    required this.borrowed,
    required this.due,
    required this.overdue,
    this.returned,
  });

  bool get isReturned => returned != null || status.toLowerCase() == 'returned';

  bool get isOverdue => !isReturned && overdue;

  factory Loan.fromJson(Map<String, dynamic> json) {
    final id = json['borrowing_id'];
    final bookId = json['book_id'];
    final borrower = json['borrower_name'];
    final email = json['borrower_email'];
    final status = json['status'];
    final borrowed = json['borrowing_date'];
    final due = json['due_date'];
    final returned = json['returned_date'];
    final overdue = json['is_overdue'];
    if (id is! int ||
        bookId is! int ||
        borrower is! String ||
        email is! String ||
        status is! String ||
        borrowed is! String ||
        due is! String ||
        (returned != null && returned is! String) ||
        overdue is! bool) {
      throw const LibraryApiException(
        'The backend returned an invalid borrowing record.',
      );
    }
    final borrowedAt = DateTime.tryParse(borrowed);
    final dueAt = DateTime.tryParse(due);
    final returnedAt = returned == null ? null : DateTime.tryParse(returned);
    if (borrowedAt == null ||
        dueAt == null ||
        (returned != null && returnedAt == null)) {
      throw const LibraryApiException(
        'The backend returned an invalid borrowing date.',
      );
    }
    return Loan(
      id: id,
      bookId: bookId,
      borrower: borrower,
      email: email,
      status: status,
      borrowed: borrowedAt,
      due: dueAt,
      returned: returnedAt,
      overdue: overdue,
    );
  }
}

class LibraryMessage {
  final int id;
  final String sender;
  final String recipient;
  final bool sentByCurrentUser;
  final String subject;
  final String body;
  final DateTime sentAt;
  final bool isRead;

  const LibraryMessage({
    required this.id,
    required this.sender,
    required this.recipient,
    required this.sentByCurrentUser,
    required this.subject,
    required this.body,
    required this.sentAt,
    required this.isRead,
  });

  factory LibraryMessage.fromJson(
    Map<String, dynamic> json, {
    required String currentUserEmail,
  }) {
    final id = json['message_id'];
    final sender = json['sender_email'];
    final recipient = json['recipient_email'];
    final subject = json['subject'];
    final body = json['body'];
    final sentAt = json['sent_at'];
    final isRead = json['is_read'];
    if (id is! int ||
        sender is! String ||
        recipient is! String ||
        subject is! String ||
        body is! String ||
        sentAt is! String ||
        isRead is! bool) {
      throw const LibraryApiException(
        'The backend returned an invalid message.',
      );
    }
    final parsedSentAt = DateTime.tryParse(sentAt);
    if (parsedSentAt == null) {
      throw const LibraryApiException(
        'The backend returned an invalid message date.',
      );
    }
    return LibraryMessage(
      id: id,
      sender: sender,
      recipient: recipient,
      sentByCurrentUser:
          sender.toLowerCase() == currentUserEmail.toLowerCase(),
      subject: subject,
      body: body,
      sentAt: parsedSentAt,
      isRead: isRead,
    );
  }
}

class _LibraryCategory {
  final int id;
  final String name;
  final String? description;

  const _LibraryCategory({
    required this.id,
    required this.name,
    this.description,
  });

  factory _LibraryCategory.fromJson(Map<String, dynamic> json) {
    final id = json['category_id'];
    final name = json['category_name'];
    final description = json['description'];
    if (id is! int ||
        name is! String ||
        (description != null && description is! String)) {
      throw const LibraryApiException(
        'The backend returned an invalid category.',
      );
    }
    return _LibraryCategory(
      id: id,
      name: name,
      description: description as String?,
    );
  }
}

List<_LibraryCategory> _parseLibraryCategories(dynamic response) {
  if (response is! List) {
    throw const LibraryApiException(
      'The backend returned an invalid category list.',
    );
  }
  return response.map((item) {
    if (item is! Map<String, dynamic>) {
      throw const LibraryApiException(
        'The backend returned an invalid category.',
      );
    }
    return _LibraryCategory.fromJson(item);
  }).toList();
}

class LibraryAccount {
  final String role;
  final String username;
  final String fullName;
  final String email;
  final String? accessToken;
  final bool isOwner;
  final String? profilePhotoFileId;

  const LibraryAccount({
    required this.role,
    required this.username,
    required this.fullName,
    required this.email,
    this.accessToken,
    this.isOwner = false,
    this.profilePhotoFileId,
  });
}

class _LibraryAccount {
  final int id;
  final String fullName;
  final String email;
  final String role;
  final bool isActive;
  final bool isOwner;
  final String? profilePhotoFileId;

  const _LibraryAccount({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    required this.isActive,
    required this.isOwner,
    this.profilePhotoFileId,
  });

  bool get isStudent => role == 'student';
  bool get isLibrarian => role == 'librarian' || role == 'librarian_pending';

  String get displayRole => switch (role) {
    'student' => 'Student',
    'librarian' => 'Librarian',
    'librarian_pending' => 'Librarian (pending)',
    'admin' => isOwner ? 'Owner/Admin' : 'Admin',
    _ => role,
  };

  factory _LibraryAccount.fromJson(Map<String, dynamic> json) {
    final id = json['user_id'];
    final fullName = json['full_name'];
    final email = json['email'];
    final role = json['role'];
    final isActive = json['is_active'];
    final isOwner = json['is_owner'];
    final profilePhotoFileId = json['profile_photo_file_id'];
    if (id is! int ||
        fullName is! String ||
        email is! String ||
        role is! String ||
        isActive is! bool ||
        isOwner is! bool ||
        (profilePhotoFileId != null && profilePhotoFileId is! String)) {
      throw const LibraryApiException(
        'The backend returned an invalid user account.',
      );
    }
    return _LibraryAccount(
      id: id,
      fullName: fullName,
      email: email,
      role: role,
      isActive: isActive,
      isOwner: isOwner,
      profilePhotoFileId: profilePhotoFileId as String?,
    );
  }
}

class LibraryApp extends StatefulWidget {
  const LibraryApp({super.key});

  @override
  State<LibraryApp> createState() => _LibraryAppState();
}

class _LibraryAppState extends State<LibraryApp> {
  String? role;
  String? userUsername;
  String? userEmail;
  String? userName;
  String? _accessToken;
  String? _profilePhotoFileId;
  bool _isOwner = false;
  String? _sessionError;
  bool _restoringSession = true;
  final BackendAuth _backendAuth = BackendAuth();
  final SecureSession _secureSession = SecureSession();

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      final accessToken = await _secureSession.readToken();
      if (accessToken == null) return;
      final identity = await _backendAuth.currentUser(accessToken);
      if (!identity.isActive) {
        await _secureSession.clear();
        return;
      }
      role = _displayRole(identity.role);
      userUsername = identity.email;
      userEmail = identity.email;
      userName = identity.fullName;
      _accessToken = accessToken;
      _isOwner = identity.isOwner;
      _profilePhotoFileId = identity.profilePhotoFileId;
    } on BackendAuthException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        await _secureSession.clear();
      } else {
        _sessionError = error.message;
      }
    } catch (error) {
      _sessionError = 'Could not restore your session: $error';
    } finally {
      if (mounted) setState(() => _restoringSession = false);
    }
  }

  Future<void> _logIn(LibraryAccount account) async {
    final accessToken = account.accessToken;
    if (accessToken == null) {
      throw const BackendAuthException(
        'The backend did not provide an authenticated session.',
      );
    }
    await _secureSession.saveToken(accessToken);

    if (!mounted) return;
    setState(() {
      role = account.role;
      userUsername = account.username;
      userEmail = account.email;
      userName = account.fullName;
      _accessToken = accessToken;
      _isOwner = account.isOwner;
      _profilePhotoFileId = account.profilePhotoFileId;
      _sessionError = null;
    });
  }

  Future<void> _logOut() async {
    await _secureSession.clear();

    if (!mounted) return;
    setState(() {
      role = null;
      userUsername = null;
      userEmail = null;
      userName = null;
      _accessToken = null;
      _isOwner = false;
      _profilePhotoFileId = null;
    });
  }

  Future<void> _changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    final accessToken = _accessToken;
    if (accessToken == null) {
      throw const BackendAuthException(
        'Sign in before changing your password.',
      );
    }
    await _backendAuth.changePassword(
      accessToken: accessToken,
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
  }

  @override
  void dispose() {
    _backendAuth.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'School Library Management System',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: bg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: navy,
          primary: navy,
          secondary: sky,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: bg,
          foregroundColor: navy,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: navy,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: Color(0xFFE7EDF4)),
          ),
        ),
      ),
      home: _restoringSession
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : role == null
          ? WelcomePage(onLogin: _logIn, sessionError: _sessionError)
          : LibraryShell(
              role: role!,
              username: userUsername ?? '',
              email: userEmail ?? '',
              name: userName ?? '',
              accessToken: _accessToken,
              isOwner: _isOwner,
              profilePhotoFileId: _profilePhotoFileId,
              onLogout: _logOut,
              onChangePassword: _changePassword,
            ),
    );
  }
}

String _displayRole(String role) => switch (role.toLowerCase()) {
  'admin' => 'Admin',
  'librarian' => 'Librarian',
  'student' => 'Student',
  _ => throw const BackendAuthException(
    'This account has an unsupported role.',
  ),
};

// ================= WELCOME / AUTHENTICATION =================

class WelcomePage extends StatelessWidget {
  final Future<void> Function(LibraryAccount) onLogin;
  final String? sessionError;

  const WelcomePage({
    super.key,
    required this.onLogin,
    required this.sessionError,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: Column(
                children: [
                  const SizedBox(height: 20),
                  Container(
                    height: 180,
                    width: 180,
                    decoration: BoxDecoration(
                      color: paleBlue,
                      borderRadius: BorderRadius.circular(35),
                    ),
                    child: const Icon(
                      Icons.local_library_rounded,
                      size: 100,
                      color: navy,
                    ),
                  ),
                  const SizedBox(height: 28),
                  const Text(
                    'SCHOOL LIBRARY',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: navy,
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const Text(
                    'MANAGEMENT SYSTEM',
                    style: TextStyle(
                      color: sky,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Explore books, borrow what you love, '
                    'and make learning easier.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.blueGrey, height: 1.5),
                  ),
                  const SizedBox(height: 32),
                  if (sessionError != null) ...[
                    Card(
                      color: const Color(0xFFFFEEEE),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          sessionError!,
                          style: const TextStyle(color: Color(0xFF9D3037)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      style: primaryButton(),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AuthPage(onLogin: onLogin),
                        ),
                      ),
                      child: const Text('Get Started'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Your books. Your knowledge. Your future.',
                    style: TextStyle(color: Colors.blueGrey, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthPage extends StatefulWidget {
  final Future<void> Function(LibraryAccount) onLogin;

  const AuthPage({super.key, required this.onLogin});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  bool registering = false;
  bool hidePassword = true;
  bool submitting = false;
  String accountType = 'student';
  final BackendAuth _backendAuth = BackendAuth();

  final formKey = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  final loginIdentifier = TextEditingController();
  final password = TextEditingController();
  final confirm = TextEditingController();

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    loginIdentifier.dispose();
    password.dispose();
    confirm.dispose();
    _backendAuth.close();
    super.dispose();
  }

  Future<void> submit() async {
    if (submitting) return;
    if (!formKey.currentState!.validate()) return;
    setState(() => submitting = true);
    try {
      final normalizedEmail = registering
          ? email.text.trim().toLowerCase()
          : loginIdentifier.text.trim().toLowerCase();
      if (registering) {
        await _backendAuth.register(
          fullName: name.text.trim(),
          email: normalizedEmail,
          password: password.text,
          accountType: accountType,
        );
        if (accountType == 'librarian') {
          if (!mounted) return;
          setState(() {
            registering = false;
            accountType = 'student';
            name.clear();
            email.clear();
            password.clear();
            confirm.clear();
          });
          formKey.currentState?.reset();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Librarian account created. Wait for Owner/Admin approval before signing in.',
              ),
              duration: Duration(seconds: 7),
            ),
          );
          return;
        }
        await _completeLogin(normalizedEmail, password.text);
      } else {
        await _completeLogin(normalizedEmail, password.text);
      }
    } on BackendAuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not complete the request: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  Future<void> _completeLogin(String email, String password) async {
    final identity = await _backendAuth.login(email, password);
    await widget.onLogin(
      LibraryAccount(
        role: _displayRole(identity.role),
        username: identity.userId.toString(),
        fullName: identity.fullName,
        email: identity.email,
        accessToken: identity.accessToken,
        isOwner: identity.isOwner,
        profilePhotoFileId: identity.profilePhotoFileId,
      ),
    );
    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  void toggleRegistration() {
    setState(() {
      registering = !registering;
      accountType = 'student';
      password.clear();
      confirm.clear();
    });
    formKey.currentState?.reset();
  }

  Future<void> _openForgotPassword() async {
    final resetEmail = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const ForgotPasswordPage()),
    );
    if (resetEmail != null && mounted) {
      loginIdentifier.text = resetEmail;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password reset. You can now sign in.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(registering ? 'Create Account' : 'Login'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Center(
                      child: Icon(
                        Icons.menu_book_rounded,
                        color: navy,
                        size: 58,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Text(
                        registering ? 'Create Account' : 'Welcome Back!',
                        style: const TextStyle(
                          color: navy,
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: Text(
                        registering
                            ? 'Choose an account type and register with your email'
                            : 'Login to your library account',
                        style: const TextStyle(color: Colors.blueGrey),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Center(
                      child: TextButton(
                        onPressed: toggleRegistration,
                        child: Text(
                          registering
                              ? 'Already have an account? Login'
                              : "Don't have an account? Create Account",
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    if (registering) ...[
                      const Text('Account Type', style: fieldLabel),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        children: [
                          ChoiceChip(
                            key: const ValueKey('registration-student'),
                            label: const Text('Student'),
                            selected: accountType == 'student',
                            onSelected: (_) =>
                                setState(() => accountType = 'student'),
                          ),
                          ChoiceChip(
                            key: const ValueKey('registration-librarian'),
                            label: const Text('Librarian'),
                            selected: accountType == 'librarian',
                            onSelected: (_) =>
                                setState(() => accountType = 'librarian'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      const Text('Full Name', style: fieldLabel),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const ValueKey('registration-name'),
                        controller: name,
                        decoration: inputStyle('Enter full name', Icons.person),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Please enter your name'
                            : null,
                      ),
                    ],
                    const SizedBox(height: 18),
                    const Text('Email Address', style: fieldLabel),
                    const SizedBox(height: 8),
                    TextFormField(
                      key: ValueKey(
                        registering ? 'registration-email' : 'login-identifier',
                      ),
                      controller: registering ? email : loginIdentifier,
                      keyboardType: TextInputType.emailAddress,
                      decoration: inputStyle(
                        'Enter email address',
                        Icons.email,
                      ),
                      validator: _validateEmailAddress,
                    ),
                    const SizedBox(height: 18),
                    const Text('Password', style: fieldLabel),
                    const SizedBox(height: 8),
                    TextFormField(
                      key: const ValueKey('account-password'),
                      controller: password,
                      obscureText: hidePassword,
                      decoration: inputStyle('Enter password', Icons.lock)
                          .copyWith(
                            suffixIcon: IconButton(
                              onPressed: () =>
                                  setState(() => hidePassword = !hidePassword),
                              icon: Icon(
                                hidePassword
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                            ),
                          ),
                      validator: registering
                          ? _validateStrongPassword
                          : (value) => value == null || value.isEmpty
                                ? 'Enter password'
                                : null,
                    ),
                    if (registering) ...[
                      const SizedBox(height: 18),
                      const Text('Confirm Password', style: fieldLabel),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const ValueKey('registration-confirm-password'),
                        controller: confirm,
                        obscureText: hidePassword,
                        decoration: inputStyle(
                          'Confirm password',
                          Icons.lock_outline,
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) {
                            return 'Confirm password';
                          }
                          if (v != password.text) {
                            return 'Passwords do not match';
                          }
                          return null;
                        },
                      ),
                    ],
                    if (!registering)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          key: const ValueKey('forgot-password-link'),
                          onPressed: submitting ? null : _openForgotPassword,
                          child: const Text('Forgot Password?'),
                        ),
                      ),
                    const SizedBox(height: 26),
                    SizedBox(
                      height: 54,
                      width: double.infinity,
                      child: ElevatedButton(
                        style: primaryButton(),
                        onPressed: submitting ? null : submit,
                        child: submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(registering ? 'Create Account' : 'Login'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Center(
                      child: Text(
                        'Your account role and library access are managed by the backend.',
                        style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String? _validateEmailAddress(String? value) {
  if (value == null || value.trim().isEmpty) return 'Enter email';
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim())) {
    return 'Enter a valid email';
  }
  return null;
}

String? _validateStrongPassword(String? value) {
  if (value == null || value.length < 8) {
    return 'Use at least 8 characters';
  }
  if (!RegExp(r'[A-Za-z]').hasMatch(value) || !RegExp(r'\d').hasMatch(value)) {
    return 'Use at least one letter and one number';
  }
  return null;
}

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _resetToken = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  final _backendAuth = BackendAuth();
  bool _enteringResetToken = false;
  bool _submitting = false;

  @override
  void dispose() {
    _email.dispose();
    _resetToken.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    _backendAuth.close();
    super.dispose();
  }

  Future<void> _submitRecoveryRequest() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      await _backendAuth.createPasswordRecoveryRequest(
        _email.text.trim().toLowerCase(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'If the account exists, the Owner/Admin will review the request.',
            ),
            duration: Duration(seconds: 6),
          ),
        );
      }
    } on BackendAuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _resetPassword() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      await _backendAuth.resetPassword(
        email: _email.text.trim().toLowerCase(),
        resetToken: _resetToken.text.trim(),
        newPassword: _newPassword.text,
      );
      if (mounted) {
        Navigator.of(context).pop(_email.text.trim().toLowerCase());
      }
    } on BackendAuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Forgot Password')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _enteringResetToken
                          ? 'Reset with an Admin token'
                          : 'Request password recovery',
                      style: const TextStyle(
                        color: navy,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _enteringResetToken
                          ? 'Enter the one-time token given to you by the Owner/Admin.'
                          : 'Submit your registered email. The Owner/Admin must approve the request and give you a one-time token through a trusted channel.',
                      style: const TextStyle(
                        color: Colors.blueGrey,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text('Email Address', style: fieldLabel),
                    const SizedBox(height: 8),
                    TextFormField(
                      key: const ValueKey('recovery-email'),
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: inputStyle(
                        'Enter registered email',
                        Icons.email,
                      ),
                      validator: _validateEmailAddress,
                    ),
                    if (_enteringResetToken) ...[
                      const SizedBox(height: 18),
                      const Text('One-time Admin Token', style: fieldLabel),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const ValueKey('recovery-token'),
                        controller: _resetToken,
                        decoration: inputStyle(
                          'Enter token provided by the Admin',
                          Icons.key,
                        ),
                        validator: (value) =>
                            value == null || value.trim().length < 32
                            ? 'Enter the Admin-issued token'
                            : null,
                      ),
                      const SizedBox(height: 18),
                      const Text('New Password', style: fieldLabel),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const ValueKey('recovery-password'),
                        controller: _newPassword,
                        obscureText: true,
                        decoration: inputStyle(
                          'At least 8 characters, including a letter and number',
                          Icons.lock,
                        ),
                        validator: _validateStrongPassword,
                      ),
                      const SizedBox(height: 18),
                      const Text('Confirm New Password', style: fieldLabel),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const ValueKey('recovery-confirm-password'),
                        controller: _confirmPassword,
                        obscureText: true,
                        decoration: inputStyle(
                          'Confirm new password',
                          Icons.lock_outline,
                        ),
                        validator: (value) => value != _newPassword.text
                            ? 'Passwords do not match'
                            : null,
                      ),
                    ],
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        style: primaryButton(),
                        onPressed: _submitting
                            ? null
                            : _enteringResetToken
                            ? _resetPassword
                            : _submitRecoveryRequest,
                        child: _submitting
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _enteringResetToken
                                    ? 'Reset Password'
                                    : 'Submit Recovery Request',
                              ),
                      ),
                    ),
                    Center(
                      child: TextButton(
                        onPressed: _submitting
                            ? null
                            : () => setState(
                                () =>
                                    _enteringResetToken = !_enteringResetToken,
                              ),
                        child: Text(
                          _enteringResetToken
                              ? 'I need to request approval'
                              : 'I already have an Admin-issued token',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ================= MAIN APP WITH NAVIGATION =================

class LibraryShell extends StatefulWidget {
  final String role, username, email, name;
  final String? accessToken;
  final bool isOwner;
  final String? profilePhotoFileId;
  final LibraryApi? api;
  final Future<void> Function() onLogout;
  final Future<void> Function(String currentPassword, String newPassword)
  onChangePassword;

  const LibraryShell({
    super.key,
    required this.role,
    required this.username,
    required this.email,
    required this.name,
    required this.accessToken,
    required this.isOwner,
    this.profilePhotoFileId,
    this.api,
    required this.onLogout,
    required this.onChangePassword,
  });

  @override
  State<LibraryShell> createState() => _LibraryShellState();
}

class _LibraryShellState extends State<LibraryShell> {
  int tab = 0;
  String search = '';
  String categoryFilter = 'All categories';
  Uint8List? profilePhoto;
  String? _profilePhotoFileId;
  bool _isLoadingBooks = false;
  bool _isLoadingBorrowings = false;
  bool _isLoadingAccounts = false;
  String? _bookLoadError;
  String? _borrowingLoadError;
  String? _accountLoadError;
  late final LibraryApi _api;
  final List<Book> books = [];
  final List<Book> _catalogueBooks = [];
  final List<_LibraryCategory> _categories = [];
  final List<Loan> loans = [];
  final List<_LibraryAccount> adminAccounts = [];
  Timer? _bookSearchTimer;
  Future<List<_LibrarianAccessRequest>>? _adminRequestsFuture;
  Future<List<_PasswordRecoveryRequest>>? _passwordRecoveryRequestsFuture;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? LibraryApi();
    _profilePhotoFileId = widget.profilePhotoFileId;
    if (widget.accessToken != null) {
      unawaited(_loadLibraryBooks());
      unawaited(_loadBorrowings());
      if (_profilePhotoFileId != null) unawaited(_loadProfilePhoto());
    }
    if (admin) {
      _adminRequestsFuture = _loadAdminRequests();
      _passwordRecoveryRequestsFuture = _loadPasswordRecoveryRequests();
      if (widget.accessToken != null) unawaited(_loadAdminAccounts());
    }
  }

  @override
  void dispose() {
    _bookSearchTimer?.cancel();
    _api.close();
    super.dispose();
  }

  Future<List<_LibrarianAccessRequest>> _loadAdminRequests() async {
    final accessToken = widget.accessToken;
    if (accessToken == null) {
      throw const LibraryApiException(
        'Sign in as an Admin to review librarian requests.',
      );
    }
    final response = await _api.get(
      '/admin/librarian-requests',
      accessToken: accessToken,
    );
    if (response is! List) {
      throw const LibraryApiException(
        'The backend returned an invalid librarian request list.',
      );
    }
    return response.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const LibraryApiException(
          'The backend returned an invalid librarian request.',
        );
      }
      return _LibrarianAccessRequest.fromJson(item);
    }).toList();
  }

  Future<List<_PasswordRecoveryRequest>> _loadPasswordRecoveryRequests() async {
    final accessToken = widget.accessToken;
    if (accessToken == null) {
      throw const LibraryApiException(
        'Sign in as an Admin to review password recovery requests.',
      );
    }
    final response = await _api.get(
      '/admin/password-recovery-requests',
      accessToken: accessToken,
    );
    if (response is! List) {
      throw const LibraryApiException(
        'The backend returned an invalid password recovery request list.',
      );
    }
    return response.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const LibraryApiException(
          'The backend returned an invalid password recovery request.',
        );
      }
      return _PasswordRecoveryRequest.fromJson(item);
    }).toList();
  }

  List<String> get categories => _categories.map((category) => category.name).toList();

  String _requireAccessToken(String purpose) {
    final accessToken = widget.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      throw LibraryApiException('Sign in to $purpose.');
    }
    return accessToken;
  }

  List<Book> _parseBooks(
    dynamic response,
    Map<int, _LibraryCategory> categoriesById,
  ) {
    if (response is! List) {
      throw const LibraryApiException(
        'The backend returned an invalid book list.',
      );
    }
    return response.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const LibraryApiException(
          'The backend returned an invalid book.',
        );
      }
      final bookId = item['book_id'];
      final categoryId = item['category_id'];
      final title = item['title'];
      final author = item['author'];
      final quantity = item['quantity'];
      final available = item['available_quantity'];
      final category = categoriesById[categoryId];
      if (bookId is! int ||
          categoryId is! int ||
          title is! String ||
          author is! String ||
          quantity is! int ||
          available is! int ||
          category == null) {
        throw const LibraryApiException(
          'The backend returned incomplete book details.',
        );
      }
      return Book(
        id: bookId,
        categoryId: categoryId,
        title: title,
        author: author,
        category: category.name,
        isbn: item['isbn'] as String? ?? '',
        description: item['description'] as String? ?? '',
        quantity: quantity,
        available: available,
        coverFileId: item['cover_file_id'] as String?,
        pdfFileId: item['pdf_file_id'] as String?,
      );
    }).toList();
  }

  Future<void> _loadLibraryBooks() async {
    final accessToken = widget.accessToken;
    if (accessToken == null) {
      if (mounted) {
        setState(() {
          _bookLoadError = 'Sign in to load books from the library.';
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _isLoadingBooks = true;
        _bookLoadError = null;
      });
    }
    try {
      final categoryResponse = await _api.get(
        '/categories',
        accessToken: accessToken,
      );
      final loadedCategories = _parseLibraryCategories(categoryResponse);
      final categoriesById = {
        for (final category in loadedCategories) category.id: category,
      };
      final bookResponse = await _api.get('/books', accessToken: accessToken);
      final loadedBooks = _parseBooks(bookResponse, categoriesById);
      if (!mounted) return;
      setState(() {
        _categories
          ..clear()
          ..addAll(loadedCategories);
        books
          ..clear()
          ..addAll(loadedBooks);
        if (categoryFilter != 'All categories' &&
            !categories.contains(categoryFilter)) {
          categoryFilter = 'All categories';
        }
        _catalogueBooks
          ..clear()
          ..addAll(loadedBooks);
      });
      if (search.isNotEmpty || categoryFilter != 'All categories') {
        await _loadCatalogueSearch();
      }
    } on LibraryApiException catch (error) {
      if (mounted) {
        setState(() => _bookLoadError = error.message);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load books: ${error.message}')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingBooks = false);
    }
  }

  Future<void> _loadCatalogueSearch() async {
    final accessToken = widget.accessToken;
    if (accessToken == null) return;
    final category = _categories.where(
      (item) => item.name == categoryFilter,
    );
    final query = <String, String>{
      if (search.trim().isNotEmpty) 'q': search.trim(),
      if (category.isNotEmpty) 'category_id': '${category.first.id}',
    };
    if (query.isEmpty) {
      if (mounted) {
        setState(() {
          _catalogueBooks
            ..clear()
            ..addAll(books);
          _bookLoadError = null;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _isLoadingBooks = true;
        _bookLoadError = null;
      });
    }
    try {
      final response = await _api.get(
        '/books',
        accessToken: accessToken,
        query: query,
      );
      final categoriesById = {
        for (final category in _categories) category.id: category,
      };
      final result = _parseBooks(response, categoriesById);
      if (mounted) {
        setState(() {
          _catalogueBooks
            ..clear()
            ..addAll(result);
        });
      }
    } on LibraryApiException catch (error) {
      if (mounted) {
        setState(() => _bookLoadError = error.message);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not search books: ${error.message}')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingBooks = false);
    }
  }

  void _scheduleCatalogueSearch(String value) {
    setState(() => search = value);
    _bookSearchTimer?.cancel();
    _bookSearchTimer = Timer(
      const Duration(milliseconds: 300),
      _loadCatalogueSearch,
    );
  }

  Future<void> _loadBorrowings() async {
    final accessToken = widget.accessToken;
    if (accessToken == null) {
      if (mounted) {
        setState(() {
          _borrowingLoadError = 'Sign in to load borrowing records.';
        });
      }
      return;
    }
    setState(() {
      _isLoadingBorrowings = true;
      _borrowingLoadError = null;
    });
    try {
      final response = await _api.get(
        librarian || admin ? '/borrowings' : '/borrowings/my',
        accessToken: accessToken,
      );
      if (response is! List) {
        throw const LibraryApiException(
          'The backend returned an invalid borrowing list.',
        );
      }
      final loaded = response.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const LibraryApiException(
            'The backend returned an invalid borrowing record.',
          );
        }
        return Loan.fromJson(item);
      }).toList();
      if (mounted) {
        setState(() {
          loans
            ..clear()
            ..addAll(loaded);
        });
      }
    } on LibraryApiException catch (error) {
      if (mounted) {
        setState(() => _borrowingLoadError = error.message);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not load borrowing records: ${error.message}'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingBorrowings = false);
    }
  }

  Future<void> _loadAdminAccounts() async {
    final accessToken = widget.accessToken;
    if (accessToken == null || !admin) return;
    setState(() {
      _isLoadingAccounts = true;
      _accountLoadError = null;
    });
    try {
      final response = await _api.get('/users', accessToken: accessToken);
      if (response is! List) {
        throw const LibraryApiException(
          'The backend returned an invalid user list.',
        );
      }
      final accounts = response.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const LibraryApiException(
            'The backend returned an invalid user account.',
          );
        }
        return _LibraryAccount.fromJson(item);
      }).toList();
      if (mounted) {
        setState(() {
          adminAccounts
            ..clear()
            ..addAll(accounts);
        });
      }
    } on LibraryApiException catch (error) {
      if (mounted) {
        setState(() => _accountLoadError = error.message);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load accounts: ${error.message}')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingAccounts = false);
    }
  }

  Future<void> _loadProfilePhoto() async {
    final fileId = _profilePhotoFileId;
    final accessToken = widget.accessToken;
    if (fileId == null || accessToken == null) return;
    try {
      final bytes = await _api.downloadFile(fileId, accessToken: accessToken);
      if (mounted) setState(() => profilePhoto = bytes);
    } on LibraryApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load profile photo: ${error.message}')),
        );
      }
    }
  }

  Future<void> _saveProfilePhoto(Uint8List bytes, String filename) async {
    final accessToken = _requireAccessToken('save your profile photo');
    final response = await _api.uploadFile(
      '/users/me/profile-photo',
      accessToken: accessToken,
      bytes: bytes,
      filename: filename,
    );
    final fileId = response['file_id'];
    if (fileId is! String) {
      throw const LibraryApiException(
        'The backend did not confirm the profile photo upload.',
      );
    }
    if (mounted) {
      setState(() {
        _profilePhotoFileId = fileId;
        profilePhoto = bytes;
      });
    }
  }

  Future<void> _deleteProfilePhoto() async {
    final accessToken = _requireAccessToken('remove your profile photo');
    await _api.delete(
      '/users/me/profile-photo',
      accessToken: accessToken,
    );
    if (mounted) {
      setState(() {
        _profilePhotoFileId = null;
        profilePhoto = null;
      });
    }
  }

  Future<void> _refreshLibraryData() async {
    await Future.wait([
      _loadLibraryBooks(),
      _loadBorrowings(),
      if (admin) _loadAdminAccounts(),
    ]);
  }

  Future<void> _setAccountStatus(
    _LibraryAccount account,
    bool activate,
  ) async {
    final accessToken = _requireAccessToken('update account status');
    final action = activate ? 'activate' : 'deactivate';
    final response = await _api.patch(
      '/admin/users/${account.id}/$action',
      accessToken: accessToken,
    );
    if (response is! Map<String, dynamic>) {
      throw const LibraryApiException(
        'The backend did not confirm the account status change.',
      );
    }
    final updatedAccount = _LibraryAccount.fromJson(response);
    if (updatedAccount.isActive != activate) {
      throw const LibraryApiException(
        'The backend returned an unexpected account status.',
      );
    }
    await _loadAdminAccounts();
  }

  void _openCategoryManagement() {
    final accessToken = widget.accessToken;
    if (accessToken == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to manage categories.')),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _CategoryManagementPage(
          accessToken: accessToken,
          onChanged: _refreshLibraryData,
        ),
      ),
    );
  }

  Future<Book> _saveBookToBackend(
    Book draft, {
    required Book? existingBook,
    required String? coverName,
  }) async {
    final accessToken = widget.accessToken;
    if (accessToken == null) {
      throw const LibraryApiException(
        'Sign in as a librarian to save book changes.',
      );
    }
    final categoryResponse = await _api.get(
      '/categories',
      accessToken: accessToken,
    );
    if (categoryResponse is! List) {
      throw const LibraryApiException(
        'The backend returned an invalid category list.',
      );
    }
    Map<String, dynamic>? matchingCategory;
    for (final item in categoryResponse) {
      if (item is Map<String, dynamic> &&
          item['category_id'] is int &&
          item['category_name'] is String &&
          (item['category_name'] as String).toLowerCase() ==
              draft.category.toLowerCase()) {
        matchingCategory = item;
        break;
      }
    }
    if (matchingCategory == null) {
      final createdCategory = await _api.post(
        '/categories',
        accessToken: accessToken,
        body: {'category_name': draft.category},
      );
      if (createdCategory is! Map<String, dynamic> ||
          createdCategory['category_id'] is! int) {
        throw const LibraryApiException(
          'The backend did not confirm the new book category.',
        );
      }
      matchingCategory = createdCategory;
    }

    final payload = <String, dynamic>{
      'category_id': matchingCategory['category_id'],
      'title': draft.title,
      'author': draft.author,
      'isbn': draft.isbn.isEmpty ? null : draft.isbn,
      'description': draft.description.isEmpty ? null : draft.description,
      'quantity': draft.quantity,
    };
    final bookResponse = existingBook == null
        ? await _api.post('/books', accessToken: accessToken, body: payload)
        : await _api.put(
            '/books/${existingBook.id}',
            accessToken: accessToken,
            body: payload,
          );
    if (bookResponse is! Map<String, dynamic> ||
        bookResponse['book_id'] is! int ||
        bookResponse['available_quantity'] is! int) {
      throw const LibraryApiException(
        'The backend did not confirm the book changes.',
      );
    }

    final bookId = bookResponse['book_id'] as int;
    var coverFileId = existingBook?.coverFileId;
    var pdfFileId = existingBook?.pdfFileId;
    try {
      if (draft.pdfBytes != null) {
        final uploadedPdf = await _api.uploadFile(
          '/books/$bookId/files/pdf',
          accessToken: accessToken,
          bytes: draft.pdfBytes!,
          filename: draft.pdfName ?? '$bookId.pdf',
        );
        final fileId = uploadedPdf['file_id'];
        if (fileId is! String) {
          throw const LibraryApiException(
            'The backend did not confirm the PDF upload.',
          );
        }
        pdfFileId = fileId;
      }
      if (draft.coverBytes != null) {
        final uploadedCover = await _api.uploadFile(
          '/books/$bookId/files/cover',
          accessToken: accessToken,
          bytes: draft.coverBytes!,
          filename: coverName ?? 'book-cover.png',
        );
        final fileId = uploadedCover['file_id'];
        if (fileId is! String) {
          throw const LibraryApiException(
            'The backend did not confirm the book-cover upload.',
          );
        }
        coverFileId = fileId;
      }
    } on LibraryApiException catch (error) {
      if (existingBook == null) {
        try {
          await _api.delete('/books/$bookId', accessToken: accessToken);
        } on LibraryApiException catch (cleanupError) {
          throw LibraryApiException(
            'The book was created, but a file upload failed: ${error.message} '
            'The new book could not be rolled back: ${cleanupError.message}',
          );
        }
      }
      throw LibraryApiException(
        existingBook == null
            ? 'The book was not added because its file upload failed: ${error.message}'
            : 'Book details were saved, but a file upload failed: ${error.message}',
      );
    }

    return Book(
      id: bookId,
      categoryId: matchingCategory['category_id'] as int,
      title: draft.title,
      author: draft.author,
      category: matchingCategory['category_name'] as String,
      isbn: draft.isbn,
      description: draft.description,
      quantity: draft.quantity,
      available: bookResponse['available_quantity'] as int,
      coverFileId: coverFileId,
      pdfFileId: pdfFileId,
      coverBytes: draft.coverBytes ?? existingBook?.coverBytes,
      pdfBytes: draft.pdfBytes ?? existingBook?.pdfBytes,
      pdfName: draft.pdfName ?? existingBook?.pdfName,
      pdfSize: draft.pdfSize ?? existingBook?.pdfSize,
    );
  }

  void _refreshAdminRequests() {
    setState(() {
      _adminRequestsFuture = _loadAdminRequests();
    });
  }

  void _refreshPasswordRecoveryRequests() {
    setState(() {
      _passwordRecoveryRequestsFuture = _loadPasswordRecoveryRequests();
    });
  }

  Future<String?> _reviewPasswordRecoveryRequest(
    int requestId,
    bool approve,
  ) async {
    final accessToken = widget.accessToken;
    if (accessToken == null) {
      throw const LibraryApiException(
        'Sign in as an Admin to review password recovery requests.',
      );
    }
    final action = approve ? 'approve' : 'reject';
    final response = await _api.post(
      '/admin/password-recovery-requests/$requestId/$action',
      accessToken: accessToken,
      body: {},
    );
    if (response is! Map<String, dynamic>) {
      throw const LibraryApiException(
        'The backend returned an invalid recovery review.',
      );
    }
    final resetToken = response['reset_token'];
    if (approve && resetToken is! String) {
      throw const LibraryApiException(
        'The backend did not return the one-time reset token.',
      );
    }
    _refreshPasswordRecoveryRequests();
    return approve ? resetToken as String : null;
  }

  Future<void> _reviewLibrarianRequest(int requestId, bool approve) async {
    final accessToken = widget.accessToken;
    if (accessToken == null) {
      throw const LibraryApiException(
        'Sign in as an Admin to review librarian requests.',
      );
    }
    final action = approve ? 'approve' : 'reject';
    await _api.post(
      '/admin/librarian-requests/$requestId/$action',
      accessToken: accessToken,
      body: {},
    );
    _refreshAdminRequests();
    await _loadAdminAccounts();
  }

  bool get librarian => widget.role.toLowerCase() == 'librarian';
  bool get admin => widget.role.toLowerCase() == 'admin' || widget.isOwner;

  int get activeLoans => loans.where((l) => !l.isReturned).length;
  int get overdueLoans => loans.where((l) => l.isOverdue).length;
  List<Loan> get studentLoans => loans
      .where((loan) => loan.email.toLowerCase() == widget.email.toLowerCase())
      .toList();

  Future<void> borrowBook(Book book) async {
    try {
      final accessToken = _requireAccessToken('borrow a book');
      if (book.available <= 0) {
        throw const LibraryApiException(
          'This book is not currently available.',
        );
      }
      final response = await _api.post(
        '/borrowings/borrow/${book.id}',
        accessToken: accessToken,
      );
      if (response is! Map<String, dynamic>) {
        throw const LibraryApiException(
          'The backend did not confirm the borrowing.',
        );
      }
      final borrowing = Loan.fromJson(response);
      await Future.wait([_loadLibraryBooks(), _loadBorrowings()]);
      if (mounted) {
        final refreshError = _bookLoadError ?? _borrowingLoadError;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              refreshError == null
                  ? 'Borrowing saved. Due ${dateText(borrowing.due)}.'
                  : 'Borrowing saved, but refreshed data could not be loaded: '
                        '$refreshError',
            ),
          ),
        );
      }
    } on LibraryApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not borrow this book: ${error.message}')),
        );
      }
    }
  }

  Future<void> returnBook(Loan loan) async {
    if (loan.isReturned) return;
    try {
      final accessToken = _requireAccessToken('return a book');
      final response = await _api.post(
        '/borrowings/${loan.id}/return',
        accessToken: accessToken,
      );
      if (response is! Map<String, dynamic>) {
        throw const LibraryApiException(
          'The backend did not confirm the return.',
        );
      }
      Loan.fromJson(response);
      await Future.wait([_loadLibraryBooks(), _loadBorrowings()]);
      if (mounted) {
        final refreshError = _bookLoadError ?? _borrowingLoadError;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              refreshError == null
                  ? 'Book return saved.'
                  : 'Return saved, but refreshed data could not be loaded: '
                        '$refreshError',
            ),
          ),
        );
      }
    } on LibraryApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not return this book: ${error.message}')),
        );
      }
    }
  }

  void addBook() => _showBookDialog();

  void editBook(Book book) => _showBookDialog(book: book);

  Future<void> _showBookDialog({Book? book}) async {
    final formKey = GlobalKey<FormState>();
    var titleValue = book?.title ?? '';
    var authorValue = book?.author ?? '';
    var categoryValue = book?.category ?? '';
    var isbnValue = book?.isbn ?? '';
    var descriptionValue = book?.description ?? '';
    var quantityValue = book?.quantity.toString() ?? '';
    Uint8List? coverBytes = book?.coverBytes;
    String? coverName;
    Uint8List? pdfBytes = book?.pdfBytes;
    String? pdfName = book?.pdfName;
    int? pdfSize = book?.pdfSize;
    var saving = false;
    String? saveError;

    Future<void> pickCover(StateSetter setDialogState) async {
      final result = await FilePicker.pickFiles(type: FileType.image);
      if (result.isEmpty) return;
      final file = result.single;
      if (!{
        'jpg',
        'jpeg',
        'png',
        'webp',
      }.contains(file.extension?.toLowerCase())) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Choose a JPG, PNG, or WebP book cover.'),
            ),
          );
        }
        return;
      }
      final bytes = await file.readAsBytes();
      if (mounted) {
        setDialogState(() {
          coverBytes = bytes;
          coverName = file.name;
        });
      }
    }

    Future<void> pickPdf(StateSetter setDialogState) async {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (result.isEmpty) return;
      final file = result.single;
      if (file.extension?.toLowerCase() != 'pdf') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please select a PDF file.')),
          );
        }
        return;
      }
      final bytes = await file.readAsBytes();
      if (bytes.length < 5 || String.fromCharCodes(bytes.take(5)) != '%PDF-') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('The selected file is not a valid PDF.'),
            ),
          );
        }
        return;
      }
      setDialogState(() {
        pdfBytes = bytes;
        pdfName = file.name;
        pdfSize = bytes.length;
      });
    }

    Widget formField(
      String initialValue,
      String label,
      IconData icon, {
      required ValueChanged<String?> onSaved,
      bool requiredField = true,
      bool number = false,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          initialValue: initialValue,
          onSaved: onSaved,
          keyboardType: number ? TextInputType.number : TextInputType.text,
          decoration: inputStyle(label, icon),
          validator: (v) {
            if (requiredField && (v == null || v.trim().isEmpty)) {
              return 'Required';
            }
            if (number) {
              final parsed = int.tryParse(v ?? '');
              if (parsed == null || parsed < 1) {
                return 'Enter a number greater than zero';
              }
            }
            return null;
          },
        ),
      );
    }

    final updatedBook = await showDialog<Book>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(book == null ? 'Add Book' : 'Edit Book'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  formField(
                    titleValue,
                    'Title',
                    Icons.menu_book,
                    onSaved: (value) => titleValue = value ?? '',
                  ),
                  formField(
                    authorValue,
                    'Author',
                    Icons.person,
                    onSaved: (value) => authorValue = value ?? '',
                  ),
                  formField(
                    categoryValue,
                    'Category',
                    Icons.category,
                    onSaved: (value) => categoryValue = value ?? '',
                  ),
                  formField(
                    isbnValue,
                    'ISBN (optional)',
                    Icons.qr_code,
                    onSaved: (value) => isbnValue = value ?? '',
                    requiredField: false,
                  ),
                  formField(
                    descriptionValue,
                    'Description (optional)',
                    Icons.description,
                    onSaved: (value) => descriptionValue = value ?? '',
                    requiredField: false,
                  ),
                  formField(
                    quantityValue,
                    'Quantity',
                    Icons.numbers,
                    onSaved: (value) => quantityValue = value ?? '',
                    number: true,
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => pickCover(setDialogState),
                      icon: const Icon(Icons.image_outlined),
                      label: Text(
                        coverBytes == null
                            ? book?.coverFileId == null
                                  ? 'Select book cover'
                                  : 'Change book cover'
                            : 'Change book cover',
                      ),
                    ),
                  ),
                  if (coverBytes != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SizedBox(
                        height: 110,
                        width: 78,
                        child: Image.memory(coverBytes!, fit: BoxFit.cover),
                      ),
                    ),
                  if (book?.coverFileId != null && coverBytes == null)
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: Text(
                          'A book cover is already saved.',
                          style: TextStyle(color: Colors.blueGrey),
                        ),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => pickPdf(setDialogState),
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: Text(
                        pdfName == null
                            ? 'Upload PDF book'
                            : 'Replace PDF book',
                      ),
                    ),
                  ),
                  if (pdfName != null || book?.pdfFileId != null)
                    Row(
                      children: [
                        const Icon(Icons.picture_as_pdf, color: Colors.red),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            pdfName == null
                                ? 'PDF available online'
                                : '$pdfName · ${formatBytes(pdfSize ?? 0)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  if (saveError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        saveError!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: primaryButton(),
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      formKey.currentState!.save();
                      final newQuantity = int.parse(quantityValue);
                      final newId =
                          book?.id ??
                          books.fold<int>(
                                0,
                                (largestId, item) =>
                                    item.id > largestId ? item.id : largestId,
                              ) +
                              1;
                      final draft = Book(
                        id: newId,
                        categoryId: book?.categoryId ?? -1,
                        title: titleValue.trim(),
                        author: authorValue.trim(),
                        category: categoryValue.trim(),
                        isbn: isbnValue.trim(),
                        description: descriptionValue.trim(),
                        quantity: newQuantity,
                        available: book?.available ?? newQuantity,
                        coverBytes: coverBytes,
                        pdfBytes: pdfBytes,
                        pdfName: pdfName,
                        pdfSize: pdfSize,
                      );
                      setDialogState(() {
                        saving = true;
                        saveError = null;
                      });
                      try {
                        final savedBook = await _saveBookToBackend(
                          draft,
                          existingBook: book,
                          coverName: coverName,
                        );
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext, savedBook);
                        }
                      } on LibraryApiException catch (error) {
                        if (dialogContext.mounted) {
                          setDialogState(() {
                            saving = false;
                            saveError = error.message;
                          });
                        }
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(book == null ? 'Add Book' : 'Save Changes'),
            ),
          ],
        ),
      ),
    );

    if (updatedBook == null || !mounted) return;
    await _loadLibraryBooks();
  }

  Future<void> deleteBook(Book book) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Book'),
        content: Text('Delete "${book.title}" from the library?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final accessToken = _requireAccessToken('delete a book');
      await _api.delete('/books/${book.id}', accessToken: accessToken);
      await _loadLibraryBooks();
    } on LibraryApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete the book: ${error.message}')),
        );
      }
    }
  }

  void openNotifications() {
    final accessToken = widget.accessToken;
    if (accessToken == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to view notifications.')),
      );
      return;
    }
    if (admin) {
      _refreshAdminRequests();
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _BackendNotificationsPage(
          accessToken: accessToken,
          onReviewRequests: admin
              ? () {
                  setState(() => tab = 4);
                  _refreshAdminRequests();
                }
              : null,
        ),
      ),
    );
  }

  void openMessages() {
    final accessToken = widget.accessToken;
    if (accessToken == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to open messages.')),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MessagesPage(
          canCompose: true,
          isStaff: librarian || admin,
          accessToken: accessToken,
          userEmail: widget.email,
        ),
      ),
    );
  }

  void openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsPage(
          name: widget.name,
          username: widget.username,
          email: widget.email,
          role: widget.role,
          profilePhoto: profilePhoto,
          accessToken: widget.accessToken,
          profilePhotoFileId: _profilePhotoFileId,
          onProfilePhotoChanged: _saveProfilePhoto,
          onProfilePhotoRemoved: _deleteProfilePhoto,
          onChangePassword: widget.onChangePassword,
          onLogout: widget.onLogout,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dashboardLoading =
        _isLoadingBooks || _isLoadingBorrowings || _isLoadingAccounts;
    final pages = admin
        ? [
            _HomeTab(
              role: 'Admin',
              name: widget.name,
              adminAccounts: adminAccounts,
              dataLoading: dashboardLoading,
              dataError:
                  _bookLoadError ?? _borrowingLoadError ?? _accountLoadError,
              adminRequestsFuture: _adminRequestsFuture,
              books: books,
              loans: loans,
              activeLoans: activeLoans,
              overdue: overdueLoans,
              availableCopies: books.fold<int>(
                0,
                (total, book) => total + book.available,
              ),
              onGoBooks: () => setState(() => tab = 1),
              onGoManage: () => setState(() => tab = 2),
              onGoBorrowers: () => setState(() => tab = 3),
              onGoLoans: () => setState(() => tab = 3),
              onAddBook: addBook,
              accessToken: widget.accessToken,
              onNotifications: openNotifications,
              onMessages: openMessages,
              profilePhoto: profilePhoto,
            ),
            BooksTab(
              books: _catalogueBooks,
              librarian: true,
              onBorrow: borrowBook,
              onEdit: editBook,
              onDelete: deleteBook,
              onAdd: addBook,
              onSearch: _scheduleCatalogueSearch,
              categories: categories,
              categoryFilter: categoryFilter,
              onCategoryChanged: (value) {
                setState(() => categoryFilter = value);
                unawaited(_loadCatalogueSearch());
              },
              accessToken: widget.accessToken,
              isLoading: _isLoadingBooks,
              loadError: _bookLoadError,
              onRefresh: _loadLibraryBooks,
            ),
            ManageTab(
              books: books,
              loans: loans,
              onAddBook: addBook,
              onManageCategories: _openCategoryManagement,
              isLoading: _isLoadingBooks || _isLoadingBorrowings,
              loadError: _bookLoadError ?? _borrowingLoadError,
            ),
            BorrowersTab(
              books: books,
              loans: loans,
              onReturn: returnBook,
              isLoading: _isLoadingBorrowings,
              loadError: _borrowingLoadError,
              onRefresh: _loadBorrowings,
            ),
            _AdminSecurityDashboard(
              accounts: adminAccounts,
              accountsLoading: _isLoadingAccounts,
              accountsError: _accountLoadError,
              onRefreshAccounts: _loadAdminAccounts,
              onSetAccountStatus: _setAccountStatus,
              requestsFuture: _adminRequestsFuture,
              onReviewRequest: _reviewLibrarianRequest,
              onRefreshRequests: _refreshAdminRequests,
              recoveryRequestsFuture: _passwordRecoveryRequestsFuture,
              onReviewRecoveryRequest: _reviewPasswordRecoveryRequest,
              onRefreshRecoveryRequests: _refreshPasswordRecoveryRequests,
            ),
            ProfileTab(
              name: widget.name,
              username: widget.username,
              email: widget.email,
              role: widget.role,
              onLogout: widget.onLogout,
              profilePhoto: profilePhoto,
              profilePhotoFileId: _profilePhotoFileId,
              onProfilePhotoChanged: _saveProfilePhoto,
              onProfilePhotoRemoved: _deleteProfilePhoto,
              onNotifications: openNotifications,
              onMessages: openMessages,
              onSettings: openSettings,
            ),
          ]
        : librarian
        ? [
            _HomeTab(
              role: widget.role,
              name: widget.name,
              books: books,
              loans: loans,
              dataLoading: dashboardLoading,
              dataError: _bookLoadError ?? _borrowingLoadError,
              activeLoans: activeLoans,
              overdue: overdueLoans,
              availableCopies: books.fold<int>(
                0,
                (total, book) => total + book.available,
              ),
              onGoBooks: () => setState(() => tab = 1),
              onGoManage: () => setState(() => tab = 2),
              onGoBorrowers: () => setState(() => tab = 3),
              onGoLoans: () => setState(() => tab = 3),
              onAddBook: addBook,
              accessToken: widget.accessToken,
              onNotifications: openNotifications,
              onMessages: openMessages,
              profilePhoto: profilePhoto,
            ),
            BooksTab(
              books: _catalogueBooks,
              librarian: true,
              onBorrow: borrowBook,
              onEdit: editBook,
              onDelete: deleteBook,
              onAdd: addBook,
              onSearch: _scheduleCatalogueSearch,
              categories: categories,
              categoryFilter: categoryFilter,
              onCategoryChanged: (value) {
                setState(() => categoryFilter = value);
                unawaited(_loadCatalogueSearch());
              },
              accessToken: widget.accessToken,
              isLoading: _isLoadingBooks,
              loadError: _bookLoadError,
              onRefresh: _loadLibraryBooks,
            ),
            ManageTab(
              books: books,
              loans: loans,
              onAddBook: addBook,
              onManageCategories: _openCategoryManagement,
              isLoading: _isLoadingBooks || _isLoadingBorrowings,
              loadError: _bookLoadError ?? _borrowingLoadError,
            ),
            BorrowersTab(
              books: books,
              loans: loans,
              onReturn: returnBook,
              isLoading: _isLoadingBorrowings,
              loadError: _borrowingLoadError,
              onRefresh: _loadBorrowings,
            ),
            ProfileTab(
              name: widget.name,
              username: widget.username,
              email: widget.email,
              role: widget.role,
              onLogout: widget.onLogout,
              profilePhoto: profilePhoto,
              profilePhotoFileId: _profilePhotoFileId,
              onProfilePhotoChanged: _saveProfilePhoto,
              onProfilePhotoRemoved: _deleteProfilePhoto,
              onNotifications: openNotifications,
              onMessages: openMessages,
              onSettings: openSettings,
            ),
          ]
        : [
            _HomeTab(
              role: widget.role,
              name: widget.name,
              books: books,
              loans: studentLoans,
              dataLoading: dashboardLoading,
              dataError: _bookLoadError ?? _borrowingLoadError,
              activeLoans: studentLoans
                  .where((loan) => !loan.isReturned)
                  .length,
              overdue: studentLoans.where((l) => l.isOverdue).length,
              availableCopies: books.fold<int>(
                0,
                (total, book) => total + book.available,
              ),
              onGoBooks: () => setState(() => tab = 1),
              onGoManage: () => setState(() => tab = 2),
              onGoBorrowers: () => setState(() => tab = 2),
              onGoLoans: () => setState(() => tab = 2),
              onAddBook: addBook,
              accessToken: widget.accessToken,
              onNotifications: openNotifications,
              onMessages: openMessages,
              profilePhoto: profilePhoto,
            ),
            BooksTab(
              books: _catalogueBooks,
              librarian: false,
              onBorrow: borrowBook,
              onEdit: editBook,
              onDelete: deleteBook,
              onAdd: addBook,
              onSearch: _scheduleCatalogueSearch,
              categories: categories,
              categoryFilter: categoryFilter,
              onCategoryChanged: (value) {
                setState(() => categoryFilter = value);
                unawaited(_loadCatalogueSearch());
              },
              accessToken: widget.accessToken,
              isLoading: _isLoadingBooks,
              loadError: _bookLoadError,
              onRefresh: _loadLibraryBooks,
            ),
            MyLoansTab(
              books: books,
              loans: studentLoans,
              onReturn: returnBook,
              accessToken: widget.accessToken,
              isLoading: _isLoadingBorrowings,
              loadError: _borrowingLoadError,
              onRefresh: _loadBorrowings,
            ),
            ProfileTab(
              name: widget.name,
              username: widget.username,
              email: widget.email,
              role: widget.role,
              onLogout: widget.onLogout,
              profilePhoto: profilePhoto,
              profilePhotoFileId: _profilePhotoFileId,
              onProfilePhotoChanged: _saveProfilePhoto,
              onProfilePhotoRemoved: _deleteProfilePhoto,
              onNotifications: openNotifications,
              onMessages: openMessages,
              onSettings: openSettings,
            ),
          ];

    final navItems = admin
        ? const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book),
              label: 'Books',
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2),
              label: 'Manage',
            ),
            NavigationDestination(
              icon: Icon(Icons.people_outline),
              selectedIcon: Icon(Icons.people),
              label: 'Borrowers',
            ),
            NavigationDestination(
              icon: Icon(Icons.admin_panel_settings_outlined),
              selectedIcon: Icon(Icons.admin_panel_settings),
              label: 'Users',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ]
        : librarian
        ? const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book),
              label: 'Books',
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory),
              label: 'Manage',
            ),
            NavigationDestination(
              icon: Icon(Icons.people_outline),
              selectedIcon: Icon(Icons.people),
              label: 'Borrowers',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ]
        : const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book),
              label: 'Books',
            ),
            NavigationDestination(
              icon: Icon(Icons.bookmark_outline),
              selectedIcon: Icon(Icons.bookmark),
              label: 'Borrowings',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ];

    return Scaffold(
      body: IndexedStack(index: tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (index) {
          setState(() => tab = index);
          if (admin && index == 4) {
            _refreshAdminRequests();
            unawaited(_loadAdminAccounts());
          }
        },
        destinations: navItems,
      ),
    );
  }
}

class _AdminSecurityDashboard extends StatefulWidget {
  final List<_LibraryAccount> accounts;
  final bool accountsLoading;
  final String? accountsError;
  final VoidCallback onRefreshAccounts;
  final Future<void> Function(_LibraryAccount account, bool activate)
  onSetAccountStatus;
  final Future<List<_LibrarianAccessRequest>>? requestsFuture;
  final Future<void> Function(int requestId, bool approve) onReviewRequest;
  final VoidCallback onRefreshRequests;
  final Future<List<_PasswordRecoveryRequest>>? recoveryRequestsFuture;
  final Future<String?> Function(int requestId, bool approve)
  onReviewRecoveryRequest;
  final VoidCallback onRefreshRecoveryRequests;
  const _AdminSecurityDashboard({
    required this.accounts,
    required this.accountsLoading,
    required this.accountsError,
    required this.onRefreshAccounts,
    required this.onSetAccountStatus,
    required this.requestsFuture,
    required this.onReviewRequest,
    required this.onRefreshRequests,
    required this.recoveryRequestsFuture,
    required this.onReviewRecoveryRequest,
    required this.onRefreshRecoveryRequests,
  });

  @override
  State<_AdminSecurityDashboard> createState() =>
      _AdminSecurityDashboardState();
}

class _AdminSecurityDashboardState extends State<_AdminSecurityDashboard> {
  String _accountFilter = 'All accounts';
  final Set<int> _busyRequests = {};
  final Set<int> _busyRecoveryRequests = {};
  final Set<int> _busyAccounts = {};
  List<_LibraryAccount> get _accounts => widget.accounts;

  int get _students =>
      _accounts.where((account) => account.isStudent).length;
  int get _librarians =>
      _accounts.where((account) => account.isLibrarian).length;
  int get _active => _accounts.where((account) => account.isActive).length;

  Future<void> _toggleAccountStatus(_LibraryAccount account) async {
    if (account.isOwner) return;
    final activate = !account.isActive;
    setState(() => _busyAccounts.add(account.id));
    try {
      await widget.onSetAccountStatus(account, activate);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              activate ? 'Account activated.' : 'Account deactivated.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update account: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyAccounts.remove(account.id));
    }
  }

  Future<void> _reviewRequest(
    _LibrarianAccessRequest request,
    bool approve,
  ) async {
    setState(() => _busyRequests.add(request.requestId));
    try {
      await widget.onReviewRequest(request.requestId, approve);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              approve
                  ? 'Librarian access approved.'
                  : 'Librarian access request rejected.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not review request: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyRequests.remove(request.requestId));
    }
  }

  Future<void> _showApplicantDetails(_LibrarianAccessRequest request) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(request.fullName),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Email: ${request.email}'),
            const SizedBox(height: 8),
            Text('Status: ${request.status}'),
            const SizedBox(height: 8),
            Text('Requested: ${dateText(request.requestedAt)}'),
            if (request.note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Application: ${request.note}'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _requestTile(_LibrarianAccessRequest request, {bool pending = false}) {
    final isBusy = _busyRequests.contains(request.requestId);
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: paleBlue,
        child: Icon(
          pending
              ? Icons.pending_actions_outlined
              : request.status == 'approved'
              ? Icons.check_circle_outline
              : Icons.cancel_outlined,
          color: pending
              ? const Color(0xFFE28B22)
              : request.status == 'approved'
              ? Colors.green
              : Colors.red,
        ),
      ),
      onTap: () => _showApplicantDetails(request),
      title: Text(request.fullName),
      subtitle: Text(
        '${request.email}\n'
        '${request.note.isEmpty ? 'No application note' : request.note}',
      ),
      isThreeLine: true,
      trailing: pending
          ? Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: isBusy
                      ? null
                      : () => _reviewRequest(request, false),
                  child: const Text('Reject'),
                ),
                ElevatedButton(
                  style: primaryButton(),
                  onPressed: isBusy
                      ? null
                      : () => _reviewRequest(request, true),
                  child: isBusy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Approve'),
                ),
              ],
            )
          : Text(request.status),
    );
  }

  Widget _requestsSection({required bool pending}) {
    return FutureBuilder<List<_LibrarianAccessRequest>>(
      future: widget.requestsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        if (snapshot.hasError) {
          return Card(
            child: ListTile(
              leading: const Icon(Icons.error_outline, color: Colors.red),
              title: const Text('Could not load librarian requests'),
              subtitle: Text('${snapshot.error}'),
              trailing: IconButton(
                tooltip: 'Retry',
                onPressed: widget.onRefreshRequests,
                icon: const Icon(Icons.refresh),
              ),
            ),
          );
        }
        final requests = (snapshot.data ?? const <_LibrarianAccessRequest>[])
            .where(
              (request) => pending
                  ? request.status == 'pending'
                  : request.status != 'pending',
            )
            .toList();
        if (requests.isEmpty) {
          return _EmptyPanel(
            icon: pending
                ? Icons.pending_actions_outlined
                : Icons.assignment_turned_in_outlined,
            message: pending
                ? 'There are no pending librarian requests.'
                : 'No librarian requests have been reviewed yet.',
          );
        }
        return Card(
          child: Column(
            children: requests
                .map((request) => _requestTile(request, pending: pending))
                .toList(),
          ),
        );
      },
    );
  }

  Future<void> _reviewRecoveryRequest(
    _PasswordRecoveryRequest request,
    bool approve,
  ) async {
    setState(() => _busyRecoveryRequests.add(request.requestId));
    try {
      final resetToken = await widget.onReviewRecoveryRequest(
        request.requestId,
        approve,
      );
      if (!mounted) return;
      if (approve && resetToken != null) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('One-time password reset token'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Give this token to the verified account holder through a trusted channel. It expires in 30 minutes and is shown only once.',
                ),
                const SizedBox(height: 12),
                SelectableText(
                  resetToken,
                  style: const TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Done'),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              approve
                  ? 'Recovery request authorized.'
                  : 'Password recovery request rejected.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not review recovery request: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busyRecoveryRequests.remove(request.requestId));
      }
    }
  }

  Widget _recoveryRequestTile(
    _PasswordRecoveryRequest request, {
    required bool pending,
  }) {
    final isBusy = _busyRecoveryRequests.contains(request.requestId);
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: paleBlue,
        child: Icon(
          pending
              ? Icons.lock_reset_outlined
              : request.status == 'approved'
              ? Icons.check_circle_outline
              : request.status == 'rejected'
              ? Icons.cancel_outlined
              : Icons.assignment_turned_in_outlined,
          color: pending
              ? const Color(0xFFE28B22)
              : request.status == 'rejected'
              ? Colors.red
              : Colors.green,
        ),
      ),
      title: Text(request.fullName),
      subtitle: Text(
        '${request.email}\n'
        'Requested ${dateText(request.requestedAt)} · ${request.status}',
      ),
      isThreeLine: true,
      trailing: pending
          ? Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: isBusy
                      ? null
                      : () => _reviewRecoveryRequest(request, false),
                  child: const Text('Reject'),
                ),
                ElevatedButton(
                  style: primaryButton(),
                  onPressed: isBusy
                      ? null
                      : () => _reviewRecoveryRequest(request, true),
                  child: isBusy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Approve'),
                ),
              ],
            )
          : Text(request.status),
    );
  }

  Widget _recoveryRequestsSection({required bool pending}) {
    return FutureBuilder<List<_PasswordRecoveryRequest>>(
      future: widget.recoveryRequestsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        if (snapshot.hasError) {
          return Card(
            child: ListTile(
              leading: const Icon(Icons.error_outline, color: Colors.red),
              title: const Text('Could not load recovery requests'),
              subtitle: Text('${snapshot.error}'),
              trailing: IconButton(
                tooltip: 'Retry',
                onPressed: widget.onRefreshRecoveryRequests,
                icon: const Icon(Icons.refresh),
              ),
            ),
          );
        }
        final requests = (snapshot.data ?? const <_PasswordRecoveryRequest>[])
            .where(
              (request) => pending
                  ? request.status == 'pending'
                  : request.status != 'pending',
            )
            .toList();
        if (requests.isEmpty) {
          return _EmptyPanel(
            icon: pending
                ? Icons.lock_reset_outlined
                : Icons.assignment_turned_in_outlined,
            message: pending
                ? 'There are no pending password recovery requests.'
                : 'No password recovery requests have been reviewed yet.',
          );
        }
        return Card(
          child: Column(
            children: requests
                .map(
                  (request) => _recoveryRequestTile(request, pending: pending),
                )
                .toList(),
          ),
        );
      },
    );
  }

  Future<void> _showAccountDetails(_LibraryAccount account) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(account.fullName),
        content: Text(
          'Email: ${account.email}\n'
          'Role: ${account.displayRole}\n'
          'Status: ${account.isActive ? 'Active' : 'Deactivated'}'
          '${account.isOwner ? '\nProtected Owner account' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleAccounts = _accounts.where((account) {
      return switch (_accountFilter) {
        'Student' => account.isStudent,
        'Librarian' => account.isLibrarian,
        'Admin' => account.role == 'admin',
        _ => true,
      };
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Admin Dashboard · Users')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (widget.accountsLoading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (widget.accountsError != null)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.error_outline, color: Colors.red),
                    title: const Text('Could not load user accounts'),
                    subtitle: Text(widget.accountsError!),
                    trailing: IconButton(
                      tooltip: 'Retry',
                      onPressed: widget.onRefreshAccounts,
                      icon: const Icon(Icons.refresh),
                    ),
                  ),
                ),
              if (!widget.accountsLoading && widget.accountsError == null)
                const SizedBox(height: 14),
              FutureBuilder<List<_LibrarianAccessRequest>>(
                future: widget.requestsFuture,
                builder: (context, snapshot) {
                  final pendingCount =
                      snapshot.data
                          ?.where((request) => request.status == 'pending')
                          .length ??
                      0;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _SecurityMetric(
                        'Students',
                        _students,
                        Icons.school_outlined,
                      ),
                      _SecurityMetric(
                        'Librarians',
                        _librarians,
                        Icons.local_library_outlined,
                      ),
                      _SecurityMetric(
                        'Pending requests',
                        pendingCount,
                        Icons.pending_actions_outlined,
                      ),
                      _SecurityMetric(
                        'Active accounts',
                        _active,
                        Icons.check_circle_outline,
                      ),
                      _SecurityMetric(
                        'Deactivated',
                        _accounts.length - _active,
                        Icons.person_off_outlined,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              const _SettingsHeading(title: 'Pending librarian applications'),
              _requestsSection(pending: true),
              const SizedBox(height: 18),
              const _SettingsHeading(
                title: 'Pending password recovery requests',
              ),
              _recoveryRequestsSection(pending: true),
              const SizedBox(height: 18),
              const _SettingsHeading(title: 'User management'),
              Wrap(
                spacing: 8,
                children: ['All accounts', 'Student', 'Librarian', 'Admin']
                    .map(
                      (filter) => ChoiceChip(
                        label: Text(filter),
                        selected: _accountFilter == filter,
                        onSelected: (_) =>
                            setState(() => _accountFilter = filter),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 8),
              if (widget.accountsLoading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (widget.accountsError == null && visibleAccounts.isEmpty)
                const _EmptyPanel(
                  icon: Icons.people_outline,
                  message: 'No accounts match this filter.',
                )
              else if (widget.accountsError == null)
                Card(
                  child: Column(
                    children: visibleAccounts
                        .map((account) {
                          final busy = _busyAccounts.contains(account.id);
                          return ListTile(
                            onTap: () => _showAccountDetails(account),
                            leading: CircleAvatar(
                              backgroundColor: paleBlue,
                              child: Icon(
                                account.isLibrarian
                                    ? Icons.local_library_outlined
                                    : account.isStudent
                                    ? Icons.school_outlined
                                    : Icons.admin_panel_settings_outlined,
                                color: navy,
                              ),
                            ),
                            title: Text(account.fullName),
                            subtitle: Text(
                              '${account.email}\n${account.displayRole} · '
                              '${account.isActive ? 'Active' : 'Deactivated'}',
                            ),
                            isThreeLine: true,
                            trailing: account.isOwner
                                ? const Text('Protected')
                                : TextButton(
                                    onPressed: busy
                                        ? null
                                        : () => _toggleAccountStatus(account),
                                    child: busy
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : Text(
                                            account.isActive
                                                ? 'Deactivate'
                                                : 'Activate',
                                          ),
                                  ),
                          );
                        })
                        .toList(),
                  ),
                ),
              const SizedBox(height: 18),
              const _SettingsHeading(title: 'Reviewed applications'),
              _requestsSection(pending: false),
              const SizedBox(height: 18),
              const _SettingsHeading(
                title: 'Reviewed password recovery requests',
              ),
              _recoveryRequestsSection(pending: false),
              const SizedBox(height: 12),
              const Text(
                'Role changes are restricted to the protected Owner/Admin controls.',
                style: TextStyle(fontSize: 12, color: Colors.blueGrey),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibrarianAccessRequest {
  final int requestId;
  final String fullName;
  final String email;
  final String note;
  final String status;
  final DateTime requestedAt;

  const _LibrarianAccessRequest({
    required this.requestId,
    required this.fullName,
    required this.email,
    required this.note,
    required this.status,
    required this.requestedAt,
  });

  factory _LibrarianAccessRequest.fromJson(Map<String, dynamic> json) {
    final requestId = json['request_id'];
    final fullName = json['applicant_full_name'];
    final email = json['applicant_email'];
    final note = json['applicant_note'];
    final status = json['status'];
    final requestedAt = json['requested_at'];
    if (requestId is! int ||
        fullName is! String ||
        email is! String ||
        status is! String ||
        requestedAt is! String) {
      throw const LibraryApiException(
        'The backend returned an invalid librarian request.',
      );
    }
    final parsedDate = DateTime.tryParse(requestedAt);
    if (parsedDate == null) {
      throw const LibraryApiException(
        'The backend returned an invalid request date.',
      );
    }
    return _LibrarianAccessRequest(
      requestId: requestId,
      fullName: fullName,
      email: email,
      note: note is String ? note : '',
      status: status,
      requestedAt: parsedDate,
    );
  }
}

class _PasswordRecoveryRequest {
  final int requestId;
  final String fullName;
  final String email;
  final String status;
  final DateTime requestedAt;

  const _PasswordRecoveryRequest({
    required this.requestId,
    required this.fullName,
    required this.email,
    required this.status,
    required this.requestedAt,
  });

  factory _PasswordRecoveryRequest.fromJson(Map<String, dynamic> json) {
    final requestId = json['request_id'];
    final fullName = json['full_name'];
    final email = json['email'];
    final status = json['status'];
    final requestedAt = json['requested_at'];
    if (requestId is! int ||
        fullName is! String ||
        email is! String ||
        status is! String ||
        requestedAt is! String) {
      throw const LibraryApiException(
        'The backend returned an invalid password recovery request.',
      );
    }
    final parsedDate = DateTime.tryParse(requestedAt);
    if (parsedDate == null) {
      throw const LibraryApiException(
        'The backend returned an invalid recovery request date.',
      );
    }
    return _PasswordRecoveryRequest(
      requestId: requestId,
      fullName: fullName,
      email: email,
      status: status,
      requestedAt: parsedDate,
    );
  }
}

class _SecurityMetric extends StatelessWidget {
  final String label;
  final int value;
  final IconData icon;

  const _SecurityMetric(this.label, this.value, this.icon);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 204,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: navy, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$value',
                      style: const TextStyle(
                        color: navy,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.blueGrey),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeTab extends StatelessWidget {
  final String role;
  final String name;
  final List<_LibraryAccount>? adminAccounts;
  final bool dataLoading;
  final String? dataError;
  final Future<List<_LibrarianAccessRequest>>? adminRequestsFuture;
  final List<Book> books;
  final List<Loan> loans;
  final String? accessToken;
  final int activeLoans;
  final int overdue;
  final int availableCopies;
  final VoidCallback onGoBooks;
  final VoidCallback onGoManage;
  final VoidCallback onGoBorrowers;
  final VoidCallback onGoLoans;
  final VoidCallback onAddBook;
  final VoidCallback onNotifications;
  final VoidCallback onMessages;
  final Uint8List? profilePhoto;

  const _HomeTab({
    required this.role,
    required this.name,
    this.adminAccounts,
    required this.dataLoading,
    this.dataError,
    this.adminRequestsFuture,
    required this.books,
    required this.loans,
    this.accessToken,
    required this.activeLoans,
    required this.overdue,
    required this.availableCopies,
    required this.onGoBooks,
    required this.onGoManage,
    required this.onGoBorrowers,
    required this.onGoLoans,
    required this.onAddBook,
    required this.onNotifications,
    required this.onMessages,
    required this.profilePhoto,
  });

  @override
  Widget build(BuildContext context) {
    final isLibrarian = role.toLowerCase() == 'librarian';
    final isAdmin = role.toLowerCase() == 'admin';
    final activeLoansList = loans.where((loan) => !loan.isReturned).toList();
    final liveAccounts = adminAccounts ?? const <_LibraryAccount>[];
    final students = liveAccounts.where((account) => account.isStudent).length;
    final librarians = liveAccounts
        .where((account) => account.isLibrarian)
        .length;
    final activeAccounts = liveAccounts
        .where((account) => account.isActive)
        .length;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.local_library_rounded, color: navy),
            SizedBox(width: 9),
            Text('School Library'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Messages',
            onPressed: onMessages,
            icon: const Icon(Icons.mark_email_unread_outlined),
          ),
          _notificationAction(isAdmin),
          const SizedBox(width: 8),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [navy, Color(0xFF24517D)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isAdmin
                                  ? 'OWNER / ADMIN OVERVIEW'
                                  : isLibrarian
                                  ? 'LIBRARY OVERVIEW'
                                  : 'YOUR READING SPACE',
                              style: const TextStyle(
                                color: Color(0xFFB8DDF5),
                                letterSpacing: 1.6,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Hello, ${name.split(' ').first}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              isAdmin
                                  ? 'Manage library accounts, books and borrowing.'
                                  : isLibrarian
                                  ? 'Your library is ready for today.'
                                  : 'Find your next favourite book today.',
                              style: const TextStyle(
                                color: Color(0xFFE0EDF8),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ProfilePhoto(
                        bytes: profilePhoto,
                        radius: 25,
                        placeholderColor: Colors.white.withValues(alpha: .16),
                        iconColor: Colors.white,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                if (isLibrarian || isAdmin) ...[
                  _sectionTitle(
                    'Today at a glance',
                    dataLoading
                        ? 'Loading live library data...'
                        : dataError ?? 'Live inventory from the library database',
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _statCard(
                        constraints.maxWidth,
                        isAdmin ? 'Total books' : 'Total copies',
                        dataError != null
                            ? '!'
                            : dataLoading
                            ? '...'
                            : isAdmin
                            ? '${books.length}'
                            : '${books.fold<int>(0, (total, book) => total + book.quantity)}',
                        Icons.menu_book_rounded,
                        navy,
                      ),
                      _statCard(
                        constraints.maxWidth,
                        'Available copies',
                        dataError != null
                            ? '!'
                            : dataLoading
                            ? '...'
                            : '$availableCopies',
                        Icons.library_add_check_rounded,
                        const Color(0xFF148C78),
                      ),
                      _statCard(
                        constraints.maxWidth,
                        'Borrowed',
                        dataError != null
                            ? '!'
                            : dataLoading
                            ? '...'
                            : '$activeLoans',
                        Icons.bookmark_added_rounded,
                        const Color(0xFFE28B22),
                      ),
                      _statCard(
                        constraints.maxWidth,
                        'Overdue',
                        dataError != null
                            ? '!'
                            : dataLoading
                            ? '...'
                            : '$overdue',
                        Icons.schedule_rounded,
                        const Color(0xFFD34F55),
                      ),
                    ],
                  ),
                  if (isAdmin) ...[
                    const SizedBox(height: 24),
                    _sectionTitle(
                      'Accounts overview',
                      dataLoading
                          ? 'Loading live user accounts...'
                          : dataError ?? 'Live accounts from the library database',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _statCard(
                          constraints.maxWidth,
                          'Students',
                          dataError != null
                              ? '!'
                              : dataLoading
                              ? '...'
                              : '$students',
                          Icons.school_outlined,
                          navy,
                        ),
                        _statCard(
                          constraints.maxWidth,
                          'Librarians',
                          dataError != null
                              ? '!'
                              : dataLoading
                              ? '...'
                              : '$librarians',
                          Icons.local_library_outlined,
                          const Color(0xFF148C78),
                        ),
                        FutureBuilder<List<_LibrarianAccessRequest>>(
                          future: adminRequestsFuture,
                          builder: (context, snapshot) {
                            final count =
                                snapshot.data
                                    ?.where(
                                      (request) => request.status == 'pending',
                                    )
                                    .length
                                    .toString() ??
                                (snapshot.hasError ? '!' : '...');
                            return _statCard(
                              constraints.maxWidth,
                              'Pending requests',
                              count,
                              Icons.pending_actions_outlined,
                              const Color(0xFFE28B22),
                            );
                          },
                        ),
                        _statCard(
                          constraints.maxWidth,
                          'Active accounts',
                          dataError != null
                              ? '!'
                              : dataLoading
                              ? '...'
                              : '$activeAccounts',
                          Icons.check_circle_outline,
                          const Color(0xFF148C78),
                        ),
                        _statCard(
                          constraints.maxWidth,
                          'Deactivated accounts',
                          dataError != null
                              ? '!'
                              : dataLoading
                              ? '...'
                              : '${liveAccounts.length - activeAccounts}',
                          Icons.person_off_outlined,
                          const Color(0xFFD34F55),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 24),
                  _sectionTitle('Quick actions', 'Manage your library'),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _quickAction(
                        constraints.maxWidth,
                        'Add a book',
                        Icons.add_rounded,
                        onAddBook,
                      ),
                      _quickAction(
                        constraints.maxWidth,
                        'Manage books',
                        Icons.inventory_2_outlined,
                        onGoManage,
                      ),
                      _quickAction(
                        constraints.maxWidth,
                        'Borrowers & returns',
                        Icons.assignment_return_outlined,
                        onGoBorrowers,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _sectionTitle('Recent activity', 'Latest borrowing records'),
                  const SizedBox(height: 8),
                  ...activeLoansList
                      .take(4)
                      .map((loan) => _activityTile(loan, books)),
                  if (activeLoansList.isEmpty)
                    const _EmptyPanel(
                      icon: Icons.history_rounded,
                      message: 'New borrowing activity will appear here.',
                    ),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: _statCard(
                          constraints.maxWidth,
                          'On loan',
                          '$activeLoans',
                          Icons.bookmark_added_rounded,
                          const Color(0xFFE28B22),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _statCard(
                          constraints.maxWidth,
                          'Overdue',
                          dataError != null
                              ? '!'
                              : dataLoading
                              ? '...'
                              : '${loans.where((loan) => loan.isOverdue).length}',
                          Icons.notifications_active_outlined,
                          const Color(0xFFD34F55),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: _sectionTitle(
                          'Available for you',
                          'A few picks from the catalogue',
                        ),
                      ),
                      TextButton(
                        onPressed: onGoBooks,
                        child: const Text('View all'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (books.isEmpty)
                    const _EmptyPanel(
                      icon: Icons.menu_book_rounded,
                      message: 'Books added by your librarian will show here.',
                    )
                  else
                    SizedBox(
                      height: 224,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: books.length > 6 ? 6 : books.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 14),
                        itemBuilder: (context, index) {
                          final book = books[index];
                          return SizedBox(
                            width: 138,
                            child: InkWell(
                              onTap: onGoBooks,
                              borderRadius: BorderRadius.circular(18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  BookCover(
                                    book: book,
                                    height: 148,
                                    accessToken: accessToken,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    book.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: navy,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    book.author,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.blueGrey,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: _sectionTitle(
                          'Recently borrowed',
                          'Your current loans',
                        ),
                      ),
                      TextButton(
                        onPressed: onGoLoans,
                        child: const Text('See all'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...loans.take(3).map((loan) => _activityTile(loan, books)),
                  if (loans.isEmpty)
                    const _EmptyPanel(
                      icon: Icons.bookmark_border_rounded,
                      message: 'Your borrowed books will appear here.',
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _notificationAction(bool isAdmin) {
    final hasLoanNotice = loans.any(
      (loan) => !loan.isReturned && loan.isOverdue,
    );
    final button = IconButton(
      tooltip: 'Notifications',
      onPressed: onNotifications,
      icon: const Icon(Icons.notifications_none_rounded),
    );
    if (!isAdmin || adminRequestsFuture == null) {
      return Badge(isLabelVisible: hasLoanNotice, child: button);
    }
    return FutureBuilder<List<_LibrarianAccessRequest>>(
      future: adminRequestsFuture,
      builder: (context, snapshot) {
        final pendingCount =
            snapshot.data
                ?.where((request) => request.status == 'pending')
                .length ??
            0;
        return Badge(
          isLabelVisible: hasLoanNotice || pendingCount > 0,
          label: pendingCount > 0 ? Text('$pendingCount') : null,
          child: button,
        );
      },
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: navy,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: const TextStyle(color: Colors.blueGrey, fontSize: 12),
        ),
      ],
    );
  }

  Widget _statCard(
    double availableWidth,
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    final width = availableWidth < 480
        ? (availableWidth - 12) / 2
        : (availableWidth - 36) / 4;
    return SizedBox(
      width: width,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 12),
              Text(
                value,
                style: const TextStyle(
                  color: navy,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.blueGrey, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickAction(
    double availableWidth,
    String title,
    IconData icon,
    VoidCallback action,
  ) {
    final width = availableWidth < 540
        ? availableWidth
        : (availableWidth - 24) / 3;
    return SizedBox(
      width: width,
      child: Card(
        child: ListTile(
          onTap: action,
          leading: CircleAvatar(
            backgroundColor: paleBlue,
            child: Icon(icon, color: navy),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700, color: navy),
          ),
          trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
        ),
      ),
    );
  }

  Widget _activityTile(Loan loan, List<Book> books) {
    final book = books.where((item) => item.id == loan.bookId).firstOrNull;
    final status = loan.isReturned
        ? 'Returned'
        : loan.isOverdue
        ? 'Overdue'
        : 'Borrowed';
    final color = loan.isReturned
        ? const Color(0xFF148C78)
        : loan.isOverdue
        ? const Color(0xFFD34F55)
        : const Color(0xFFE28B22);
    return Card(
      child: ListTile(
        leading: book == null
            ? const CircleAvatar(
                backgroundColor: paleBlue,
                child: Icon(Icons.menu_book_rounded, color: navy),
              )
            : SizedBox(
                width: 42,
                height: 52,
                child: BookCover(
                  book: book,
                  height: 52,
                  compact: true,
                  accessToken: accessToken,
                ),
              ),
        title: Text(
          book?.title ?? 'Book unavailable',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, color: navy),
        ),
        subtitle: Text(
          '${dateText(loan.borrowed)}  ·  Due ${dateText(loan.due)}',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: _StatusPill(label: status, color: color),
      ),
    );
  }
}

class BooksTab extends StatelessWidget {
  final List<Book> books;
  final bool librarian;
  final Function(Book) onBorrow;
  final Function(Book) onEdit;
  final Function(Book) onDelete;
  final VoidCallback onAdd;
  final ValueChanged<String> onSearch;
  final List<String> categories;
  final String categoryFilter;
  final ValueChanged<String> onCategoryChanged;
  final String? accessToken;
  final bool isLoading;
  final String? loadError;
  final Future<void> Function() onRefresh;

  const BooksTab({
    super.key,
    required this.books,
    required this.librarian,
    required this.onBorrow,
    required this.onEdit,
    required this.onDelete,
    required this.onAdd,
    required this.onSearch,
    required this.categories,
    required this.categoryFilter,
    required this.onCategoryChanged,
    this.accessToken,
    this.isLoading = false,
    this.loadError,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Book catalogue'),
        actions: [
          if (librarian)
            IconButton(
              onPressed: onAdd,
              tooltip: 'Add book',
              icon: const Icon(Icons.add),
            ),
        ],
      ),
      body: Column(
        children: [
          if (isLoading) const LinearProgressIndicator(),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                child: Column(
                  children: [
                    TextField(
                      onChanged: onSearch,
                      decoration: inputStyle(
                        'Search by title or author',
                        Icons.search_rounded,
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: categoryFilter,
                      decoration: inputStyle(
                        'Filter by category',
                        Icons.tune_rounded,
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: 'All categories',
                          child: Text('All categories'),
                        ),
                        ...categories.map(
                          (category) => DropdownMenuItem(
                            value: category,
                            child: Text(category),
                          ),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) onCategoryChanged(value);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: loadError != null
                ? ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Card(
                        child: ListTile(
                          leading: const Icon(
                            Icons.error_outline,
                            color: Colors.red,
                          ),
                          title: const Text('Could not load catalogue'),
                          subtitle: Text(loadError!),
                          trailing: IconButton(
                            tooltip: 'Retry',
                            onPressed: onRefresh,
                            icon: const Icon(Icons.refresh),
                          ),
                        ),
                      ),
                    ],
                  )
                : isLoading && books.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : books.isEmpty
                ? const _EmptyPanel(
                    icon: Icons.search_off_rounded,
                    message: 'No books match your search.',
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 1000
                          ? 4
                          : constraints.maxWidth >= 700
                          ? 3
                          : constraints.maxWidth >= 430
                          ? 2
                          : 1;
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          mainAxisExtent: 305,
                        ),
                        itemCount: books.length,
                        itemBuilder: (context, index) {
                          final book = books[index];
                          return _BookCard(
                            book: book,
                            librarian: librarian,
                            accessToken: accessToken,
                            onBorrow: () => showBookDetails(context, book),
                            onEdit: () => onEdit(book),
                            onDelete: () => onDelete(book),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void showBookDetails(BuildContext context, Book book) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        contentPadding: const EdgeInsets.fromLTRB(22, 24, 22, 8),
        content: SizedBox(
          width: 430,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: BookCover(
                  book: book,
                  height: 190,
                  width: 135,
                  accessToken: accessToken,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                book.title,
                style: const TextStyle(
                  color: navy,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'by ${book.author}',
                style: const TextStyle(color: Colors.blueGrey),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  _StatusPill(label: book.category, color: navy),
                  _StatusPill(
                    label: book.available > 0 ? 'Available' : 'On loan',
                    color: book.available > 0
                        ? const Color(0xFF148C78)
                        : const Color(0xFFD34F55),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                book.description.trim().isEmpty
                    ? 'No description is available for this title.'
                    : book.description,
                style: const TextStyle(height: 1.5),
              ),
              const SizedBox(height: 8),
              Text(
                book.pdfBytes == null && book.pdfFileId == null
                    ? 'No digital PDF has been uploaded for this title.'
                    : 'Digital PDF available for online reading.',
                style: const TextStyle(color: Colors.blueGrey, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Text(
                '${book.available} of ${book.quantity} copies available',
                style: const TextStyle(
                  color: Colors.blueGrey,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
          if (!librarian)
            ElevatedButton(
              style: primaryButton(),
              onPressed: book.available > 0
                  ? () {
                      Navigator.pop(dialogContext);
                      onBorrow(book);
                    }
                  : null,
              child: const Text('Borrow book'),
            ),
          OutlinedButton.icon(
            onPressed: book.pdfBytes == null && book.pdfFileId == null
                ? () => ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'This book is not available for online reading yet.',
                      ),
                    ),
                  )
                : () {
                    Navigator.pop(dialogContext);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            PdfReaderPage(book: book, accessToken: accessToken),
                      ),
                    );
                  },
            icon: const Icon(Icons.menu_book_outlined),
            label: Text(
              book.pdfBytes == null && book.pdfFileId == null
                  ? 'Read online unavailable'
                  : 'Read online',
            ),
          ),
        ],
      ),
    );
  }
}

class _BookCard extends StatelessWidget {
  final Book book;
  final bool librarian;
  final String? accessToken;
  final VoidCallback onBorrow;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _BookCard({
    required this.book,
    required this.librarian,
    required this.accessToken,
    required this.onBorrow,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isAvailable = book.available > 0;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onBorrow,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Row(
                  children: [
                    BookCover(
                      book: book,
                      height: 160,
                      width: 112,
                      accessToken: accessToken,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _StatusPill(
                            label: book.category,
                            color: const Color(0xFF427A9B),
                          ),
                          const Spacer(),
                          Icon(
                            isAvailable
                                ? Icons.check_circle_outline_rounded
                                : Icons.schedule_rounded,
                            color: isAvailable
                                ? const Color(0xFF148C78)
                                : const Color(0xFFD34F55),
                            size: 19,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isAvailable ? 'Available' : 'Currently on loan',
                            maxLines: 2,
                            style: TextStyle(
                              color: isAvailable
                                  ? const Color(0xFF148C78)
                                  : const Color(0xFFD34F55),
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${book.available}/${book.quantity} copies',
                            style: const TextStyle(
                              color: Colors.blueGrey,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                book.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                book.author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.blueGrey, fontSize: 12),
              ),
              const SizedBox(height: 8),
              if (librarian)
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit'),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Delete book',
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline_rounded),
                      color: const Color(0xFFD34F55),
                    ),
                  ],
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: isAvailable ? onBorrow : null,
                    style: primaryButton(),
                    child: const Text('View details'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ================= LIBRARIAN MANAGEMENT =================

class ManageTab extends StatelessWidget {
  final List<Book> books;
  final List<Loan> loans;
  final VoidCallback onAddBook;
  final VoidCallback onManageCategories;
  final bool isLoading;
  final String? loadError;

  const ManageTab({
    super.key,
    required this.books,
    required this.loans,
    required this.onAddBook,
    required this.onManageCategories,
    required this.isLoading,
    required this.loadError,
  });

  @override
  Widget build(BuildContext context) {
    final borrowed = loans.where((l) => !l.isReturned).length;
    final returned = loans.where((l) => l.isReturned).length;
    final overdue = loans.where((l) => l.isOverdue).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Library Management')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (isLoading) const LinearProgressIndicator(),
          if (loadError != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.error_outline, color: Colors.red),
                title: const Text('Some library data could not be loaded'),
                subtitle: Text(loadError!),
              ),
            ),
          const Text(
            'Manage your library inventory.',
            style: TextStyle(color: Colors.blueGrey),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: managementStat(
                  'Books',
                  books.length.toString(),
                  Icons.book,
                  navy,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: managementStat(
                  'Borrowed',
                  borrowed.toString(),
                  Icons.bookmark,
                  Colors.orange,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: managementStat(
                  'Returned',
                  returned.toString(),
                  Icons.check_circle,
                  Colors.green,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: managementStat(
                  'Overdue',
                  overdue.toString(),
                  Icons.warning,
                  Colors.red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const Text(
            'Book Inventory',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: navy,
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            style: primaryButton(),
            onPressed: onAddBook,
            icon: const Icon(Icons.add),
            label: const Text('Add New Book'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onManageCategories,
            icon: const Icon(Icons.category_outlined),
            label: const Text('Manage Categories'),
          ),
          const SizedBox(height: 20),
          const Text(
            'Inventory Summary',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: navy,
            ),
          ),
          const SizedBox(height: 8),
          ...books.map(
            (b) => Card(
              elevation: 0,
              color: Colors.white,
              child: ListTile(
                title: Text(
                  b.title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${b.category} • ${b.available} available of ${b.quantity}',
                ),
                leading: const Icon(Icons.menu_book, color: navy),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget managementStat(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.bold,
              color: navy,
            ),
          ),
          Text(
            title,
            style: const TextStyle(color: Colors.blueGrey, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _CategoryManagementPage extends StatefulWidget {
  final String accessToken;
  final Future<void> Function() onChanged;

  const _CategoryManagementPage({
    required this.accessToken,
    required this.onChanged,
  });

  @override
  State<_CategoryManagementPage> createState() =>
      _CategoryManagementPageState();
}

class _CategoryManagementPageState extends State<_CategoryManagementPage> {
  final LibraryApi _api = LibraryApi();
  List<_LibraryCategory> _categories = [];
  bool _isLoading = true;
  final Set<int> _busyCategories = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCategories());
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final response = await _api.get(
        '/categories',
        accessToken: widget.accessToken,
      );
      final categories = _parseLibraryCategories(response);
      if (mounted) setState(() => _categories = categories);
    } on LibraryApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showCategoryDialog({_LibraryCategory? category}) async {
    final name = TextEditingController(text: category?.name ?? '');
    final description = TextEditingController(
      text: category?.description ?? '',
    );
    final formKey = GlobalKey<FormState>();
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(category == null ? 'Add category' : 'Edit category'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: name,
                decoration: inputStyle('Category name', Icons.category),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a category name'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: description,
                minLines: 2,
                maxLines: 3,
                decoration: inputStyle('Description (optional)', Icons.notes),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: primaryButton(),
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(dialogContext, {
                'category_name': name.text.trim(),
                'description': description.text.trim(),
              });
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    name.dispose();
    description.dispose();
    if (values == null) return;
    try {
      final body = <String, dynamic>{
        'category_name': values['category_name'],
        'description': values['description']!.isEmpty
            ? null
            : values['description'],
      };
      if (category == null) {
        await _api.post(
          '/categories',
          accessToken: widget.accessToken,
          body: body,
        );
      } else {
        await _api.put(
          '/categories/${category.id}',
          accessToken: widget.accessToken,
          body: body,
        );
      }
      await _loadCategories();
      await widget.onChanged();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              category == null
                  ? 'Category saved.'
                  : 'Category changes saved.',
            ),
          ),
        );
      }
    } on LibraryApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save category: ${error.message}')),
        );
      }
    }
  }

  Future<void> _deleteCategory(_LibraryCategory category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete category'),
        content: Text(
          'Delete "${category.name}"? The backend will prevent deletion if books still use it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busyCategories.add(category.id));
    try {
      await _api.delete(
        '/categories/${category.id}',
        accessToken: widget.accessToken,
      );
      await _loadCategories();
      await widget.onChanged();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Category deleted.')),
        );
      }
    } on LibraryApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete category: ${error.message}')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyCategories.remove(category.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Book Categories'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loadCategories,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCategoryDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Add category'),
        backgroundColor: navy,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: ListTile(
                leading: const Icon(Icons.error_outline, color: Colors.red),
                title: const Text('Could not load categories'),
                subtitle: Text(_error!),
                trailing: IconButton(
                  tooltip: 'Retry',
                  onPressed: _loadCategories,
                  icon: const Icon(Icons.refresh),
                ),
              ),
            )
          : _categories.isEmpty
          ? const _EmptyPanel(
              icon: Icons.category_outlined,
              message: 'There are no categories yet.',
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: _categories.map((category) {
                final busy = _busyCategories.contains(category.id);
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.category_outlined, color: navy),
                    title: Text(category.name),
                    subtitle: category.description == null
                        ? null
                        : Text(category.description!),
                    trailing: Wrap(
                      children: [
                        IconButton(
                          tooltip: 'Edit category',
                          onPressed: busy
                              ? null
                              : () => _showCategoryDialog(category: category),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Delete category',
                          onPressed: busy
                              ? null
                              : () => _deleteCategory(category),
                          icon: busy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.delete_outline,
                                  color: Colors.red,
                                ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }
}

// ================= BORROWERS & RETURNS =================

class BorrowersTab extends StatefulWidget {
  final List<Book> books;
  final List<Loan> loans;
  final Function(Loan) onReturn;
  final bool isLoading;
  final String? loadError;
  final Future<void> Function() onRefresh;

  const BorrowersTab({
    super.key,
    required this.books,
    required this.loans,
    required this.onReturn,
    required this.isLoading,
    required this.loadError,
    required this.onRefresh,
  });

  @override
  State<BorrowersTab> createState() => _BorrowersTabState();
}

class _BorrowersTabState extends State<BorrowersTab> {
  String search = '';
  String statusFilter = 'All records';

  Book? findBook(int id) {
    for (final b in widget.books) {
      if (b.id == id) return b;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final visibleLoans = widget.loans.where((loan) {
      final book = findBook(loan.bookId);
      final query = search.trim().toLowerCase();
      final matchesQuery =
          loan.borrower.toLowerCase().contains(query) ||
          loan.email.toLowerCase().contains(query) ||
          (book?.title.toLowerCase().contains(query) ?? false);
      final status = loan.isReturned
          ? 'Returned'
          : loan.isOverdue
          ? 'Overdue'
          : 'Borrowed';
      return matchesQuery &&
          (statusFilter == 'All records' || status == statusFilter);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Borrowers & Returns')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 950),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Column(
                  children: [
                    TextField(
                      onChanged: (value) => setState(() => search = value),
                      decoration: inputStyle(
                        'Search student, email or book',
                        Icons.search_rounded,
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: statusFilter,
                      decoration: inputStyle('Filter status', Icons.filter_alt),
                      items: const [
                        DropdownMenuItem(
                          value: 'All records',
                          child: Text('All records'),
                        ),
                        DropdownMenuItem(
                          value: 'Borrowed',
                          child: Text('Borrowed'),
                        ),
                        DropdownMenuItem(
                          value: 'Overdue',
                          child: Text('Overdue'),
                        ),
                        DropdownMenuItem(
                          value: 'Returned',
                          child: Text('Returned'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => statusFilter = value);
                        }
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: widget.loadError != null
                    ? ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          Card(
                            child: ListTile(
                              leading: const Icon(
                                Icons.error_outline,
                                color: Colors.red,
                              ),
                              title: const Text(
                                'Could not load borrowing records',
                              ),
                              subtitle: Text(widget.loadError!),
                              trailing: IconButton(
                                tooltip: 'Retry',
                                onPressed: widget.onRefresh,
                                icon: const Icon(Icons.refresh),
                              ),
                            ),
                          ),
                        ],
                      )
                    : widget.isLoading && visibleLoans.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : visibleLoans.isEmpty
                    ? _EmptyPanel(
                        icon: Icons.people_outline_rounded,
                        message: widget.loans.isEmpty
                            ? 'No borrowing records yet.'
                            : 'No records match these filters.',
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Text(
                              'Student borrowing records',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: navy,
                              ),
                            ),
                          ),
                          ...visibleLoans.map((loan) {
                            final book = findBook(loan.bookId);
                            final status = loan.isReturned
                                ? 'Returned'
                                : loan.isOverdue
                                ? 'Overdue'
                                : 'Borrowed';
                            final statusColor = loan.isReturned
                                ? const Color(0xFF148C78)
                                : loan.isOverdue
                                ? const Color(0xFFD34F55)
                                : const Color(0xFFE28B22);

                            return Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              child: Padding(
                                padding: const EdgeInsets.all(15),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const CircleAvatar(
                                          backgroundColor: paleBlue,
                                          child: Icon(
                                            Icons.person,
                                            color: navy,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                loan.borrower,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  color: navy,
                                                ),
                                              ),
                                              Text(
                                                loan.email,
                                                style: const TextStyle(
                                                  color: Colors.blueGrey,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        _StatusPill(
                                          label: status,
                                          color: statusColor,
                                        ),
                                      ],
                                    ),
                                    const Divider(height: 22),
                                    Text(
                                      'Book: ${book?.title ?? "Book unavailable"}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Borrowed: ${dateText(loan.borrowed)}   ·   Due: ${dateText(loan.due)}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.blueGrey,
                                      ),
                                    ),
                                    if (loan.returned != null)
                                      Text(
                                        'Returned: ${dateText(loan.returned!)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF148C78),
                                        ),
                                      ),
                                    if (!loan.isReturned) ...[
                                      const SizedBox(height: 12),
                                      SizedBox(
                                        width: double.infinity,
                                        child: ElevatedButton.icon(
                                          onPressed: () =>
                                              widget.onReturn(loan),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(
                                              0xFF148C78,
                                            ),
                                            foregroundColor: Colors.white,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                          ),
                                          icon: const Icon(
                                            Icons.assignment_return,
                                          ),
                                          label: const Text('Mark as Returned'),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ================= STUDENT MY BORROWINGS =================

class MyLoansTab extends StatelessWidget {
  final List<Book> books;
  final List<Loan> loans;
  final Function(Loan) onReturn;
  final String? accessToken;
  final bool isLoading;
  final String? loadError;
  final Future<void> Function() onRefresh;

  const MyLoansTab({
    super.key,
    required this.books,
    required this.loans,
    required this.onReturn,
    this.accessToken,
    required this.isLoading,
    required this.loadError,
    required this.onRefresh,
  });

  Book? findBook(int id) {
    for (final b in books) {
      if (b.id == id) return b;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final active = loans.where((l) => !l.isReturned).length;
    final completed = loans.where((l) => l.isReturned).length;

    return Scaffold(
      appBar: AppBar(title: const Text('My Borrowings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (isLoading) const LinearProgressIndicator(),
          if (loadError != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.error_outline, color: Colors.red),
                title: const Text('Could not load borrowing records'),
                subtitle: Text(loadError!),
                trailing: IconButton(
                  tooltip: 'Retry',
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh),
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: loanStat('Active', active, Icons.bookmark, orange),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: loanStat(
                  'Returned',
                  completed,
                  Icons.check_circle,
                  Colors.green,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text(
            'My Books',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
              color: navy,
            ),
          ),
          const SizedBox(height: 10),
          if (loans.isEmpty && !isLoading && loadError == null)
            const Padding(
              padding: EdgeInsets.all(25),
              child: Column(
                children: [
                  Icon(Icons.menu_book, size: 55, color: sky),
                  SizedBox(height: 12),
                  Text('You have not borrowed any books yet.'),
                ],
              ),
            ),
          ...loans.map((loan) {
            final book = findBook(loan.bookId);
            final status = loan.isReturned
                ? 'Returned'
                : loan.isOverdue
                ? 'Overdue'
                : 'Borrowed';
            final statusColor = loan.isReturned
                ? Colors.green
                : loan.isOverdue
                ? Colors.red
                : Colors.orange;
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 52,
                          height: 66,
                          child: book == null
                              ? const CircleAvatar(
                                  backgroundColor: paleBlue,
                                  child: Icon(Icons.menu_book, color: navy),
                                )
                              : BookCover(
                                  book: book,
                                  height: 66,
                                  compact: true,
                                  accessToken: accessToken,
                                ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            book?.title ?? 'Book unavailable',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: navy,
                            ),
                          ),
                        ),
                        _StatusPill(label: status, color: statusColor),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Borrowed: ${dateText(loan.borrowed)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    Text(
                      'Due: ${dateText(loan.due)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    if (loan.returned != null)
                      Text(
                        'Returned: ${dateText(loan.returned!)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    const SizedBox(height: 8),
                    if (!loan.isReturned) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: loan.isOverdue
                              ? const Color(0xFFFFEEEE)
                              : const Color(0xFFFFF6E8),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              loan.isOverdue
                                  ? Icons.warning_amber_rounded
                                  : Icons.notifications_active_outlined,
                              color: statusColor,
                              size: 19,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                loan.isOverdue
                                    ? 'This book is overdue. Please return it to the librarian.'
                                    : 'Please return this book by ${dateText(loan.due)}.',
                                style: const TextStyle(
                                  color: navy,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

const orange = Color(0xFFFF9800);

Widget loanStat(String title, int value, IconData icon, Color color) {
  return Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: Colors.grey.shade200),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color),
        const SizedBox(height: 7),
        Text(
          '$value',
          style: const TextStyle(
            fontSize: 24,
            color: navy,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(title, style: const TextStyle(color: Colors.blueGrey)),
      ],
    ),
  );
}

class _BackendNotificationsPage extends StatefulWidget {
  final String accessToken;
  final VoidCallback? onReviewRequests;

  const _BackendNotificationsPage({
    required this.accessToken,
    required this.onReviewRequests,
  });

  @override
  State<_BackendNotificationsPage> createState() =>
      _BackendNotificationsPageState();
}

class _BackendNotificationsPageState extends State<_BackendNotificationsPage> {
  final LibraryApi _api = LibraryApi();
  late Future<List<_BackendNotification>> _notifications;

  @override
  void initState() {
    super.initState();
    _notifications = _loadNotifications();
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<List<_BackendNotification>> _loadNotifications() async {
    final response = await _api.get(
      '/notifications',
      accessToken: widget.accessToken,
    );
    if (response is! List) {
      throw const LibraryApiException(
        'The backend returned an invalid notifications list.',
      );
    }
    return response.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const LibraryApiException(
          'The backend returned an invalid notification.',
        );
      }
      return _BackendNotification.fromJson(item);
    }).toList();
  }

  void _refresh() {
    setState(() => _notifications = _loadNotifications());
  }

  Future<void> _markRead(_BackendNotification notification) async {
    if (notification.isRead) return;
    try {
      await _api.patch(
        '/notifications/${notification.notificationId}/read',
        accessToken: widget.accessToken,
      );
      if (mounted) _refresh();
    } on LibraryApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: FutureBuilder<List<_BackendNotification>>(
            future: _notifications,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Card(
                      child: ListTile(
                        leading: const Icon(
                          Icons.error_outline,
                          color: Colors.red,
                        ),
                        title: const Text('Could not load notifications'),
                        subtitle: Text('${snapshot.error}'),
                        trailing: IconButton(
                          tooltip: 'Retry',
                          onPressed: _refresh,
                          icon: const Icon(Icons.refresh),
                        ),
                      ),
                    ),
                  ],
                );
              }
              final notifications =
                  snapshot.data ?? const <_BackendNotification>[];
              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (widget.onReviewRequests != null) ...[
                    ElevatedButton.icon(
                      style: primaryButton(),
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onReviewRequests!();
                      },
                      icon: const Icon(Icons.pending_actions_outlined),
                      label: const Text('Review librarian requests'),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (notifications.isEmpty)
                    const _EmptyPanel(
                      icon: Icons.notifications_none_rounded,
                      message: 'You have no backend notifications.',
                    )
                  else
                    ...notifications.map(
                      (notification) => Card(
                        child: ListTile(
                          onTap: () => _markRead(notification),
                          leading: CircleAvatar(
                            backgroundColor: notification.isRead
                                ? paleBlue
                                : const Color(0xFFFFF1D5),
                            child: Icon(
                              notification.eventType ==
                                      'librarian_request_submitted'
                                  ? Icons.person_add_alt_1_outlined
                                  : Icons.notifications_active_outlined,
                              color: notification.isRead
                                  ? navy
                                  : const Color(0xFFE28B22),
                            ),
                          ),
                          title: Text(
                            notification.title,
                            style: TextStyle(
                              color: navy,
                              fontWeight: notification.isRead
                                  ? FontWeight.w500
                                  : FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            '${notification.body}\n'
                            '${dateText(notification.createdAt)}',
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BackendNotification {
  final int notificationId;
  final String eventType;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool isRead;

  const _BackendNotification({
    required this.notificationId,
    required this.eventType,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.isRead,
  });

  factory _BackendNotification.fromJson(Map<String, dynamic> json) {
    final notificationId = json['notification_id'];
    final eventType = json['event_type'];
    final title = json['title'];
    final body = json['body'];
    final createdAt = json['created_at'];
    final isRead = json['is_read'];
    if (notificationId is! int ||
        eventType is! String ||
        title is! String ||
        body is! String ||
        createdAt is! String ||
        isRead is! bool) {
      throw const LibraryApiException(
        'The backend returned an invalid notification.',
      );
    }
    final parsedDate = DateTime.tryParse(createdAt);
    if (parsedDate == null) {
      throw const LibraryApiException(
        'The backend returned an invalid notification date.',
      );
    }
    return _BackendNotification(
      notificationId: notificationId,
      eventType: eventType,
      title: title,
      body: body,
      createdAt: parsedDate,
      isRead: isRead,
    );
  }
}

class MessagesPage extends StatefulWidget {
  final bool canCompose;
  final bool isStaff;
  final String accessToken;
  final String userEmail;

  const MessagesPage({
    super.key,
    required this.canCompose,
    required this.isStaff,
    required this.accessToken,
    required this.userEmail,
  });

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  final LibraryApi _api = LibraryApi();
  final Set<int> _busyMessages = {};
  List<LibraryMessage> _messages = [];
  bool _isLoading = true;
  bool _sentFolder = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    unawaited(_loadMessages());
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final response = await _api.get(
        '/messages',
        accessToken: widget.accessToken,
        query: {'folder': _sentFolder ? 'sent' : 'inbox'},
      );
      if (response is! List) {
        throw const LibraryApiException(
          'The backend returned an invalid message list.',
        );
      }
      final messages = response.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const LibraryApiException(
            'The backend returned an invalid message.',
          );
        }
        return LibraryMessage.fromJson(
          item,
          currentUserEmail: widget.userEmail,
        );
      }).toList();
      if (mounted) {
        setState(() => _messages = messages);
      }
    } on LibraryApiException catch (error) {
      if (mounted) setState(() => _loadError = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _markRead(LibraryMessage message) async {
    if (message.isRead || _sentFolder) return;
    setState(() => _busyMessages.add(message.id));
    try {
      await _api.patch(
        '/messages/${message.id}/read',
        accessToken: widget.accessToken,
      );
      if (mounted) {
        setState(() {
          final index = _messages.indexWhere((item) => item.id == message.id);
          if (index >= 0) {
            final current = _messages[index];
            _messages[index] = LibraryMessage(
              id: current.id,
              sender: current.sender,
              recipient: current.recipient,
              sentByCurrentUser: current.sentByCurrentUser,
              subject: current.subject,
              body: current.body,
              sentAt: current.sentAt,
              isRead: true,
            );
          }
        });
      }
    } on LibraryApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not mark message as read: ${error.message}')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyMessages.remove(message.id));
    }
  }

  Future<void> _openMessage(LibraryMessage message) async {
    await _markRead(message);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(message.subject),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _sentFolder
                    ? 'To: ${message.recipient}'
                    : 'From: ${message.sender}',
                style: const TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(dateText(message.sentAt)),
              const Divider(height: 24),
              Text(message.body),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Messages'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loadMessages,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: widget.canCompose
          ? FloatingActionButton.extended(
              onPressed: _compose,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Compose'),
              backgroundColor: navy,
              foregroundColor: Colors.white,
            )
          : null,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Inbox'),
                      selected: !_sentFolder,
                      onSelected: (_) {
                        if (_sentFolder) {
                          setState(() => _sentFolder = false);
                          unawaited(_loadMessages());
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Sent'),
                      selected: _sentFolder,
                      onSelected: (_) {
                        if (!_sentFolder) {
                          setState(() => _sentFolder = true);
                          unawaited(_loadMessages());
                        }
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _loadError != null
                    ? Center(
                        child: ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(20),
                          children: [
                            Card(
                              child: ListTile(
                                leading: const Icon(
                                  Icons.error_outline,
                                  color: Colors.red,
                                ),
                                title: const Text('Could not load messages'),
                                subtitle: Text(_loadError!),
                                trailing: IconButton(
                                  tooltip: 'Retry',
                                  onPressed: _loadMessages,
                                  icon: const Icon(Icons.refresh),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : _messages.isEmpty
                    ? _EmptyPanel(
                        icon: Icons.mark_email_read_outlined,
                        message: _sentFolder
                            ? 'Sent messages will appear here.'
                            : 'Your inbox is empty.',
                      )
                    : ListView(
                  padding: const EdgeInsets.all(20),
                  children: _messages
                      .map(
                        (message) {
                          final busy = _busyMessages.contains(message.id);
                          return Card(
                            child: ListTile(
                            onTap: busy ? null : () => _openMessage(message),
                            contentPadding: const EdgeInsets.all(16),
                            leading: CircleAvatar(
                              backgroundColor: paleBlue,
                              child: Icon(
                                _sentFolder
                                    ? Icons.outgoing_mail
                                    : Icons.mark_email_unread_outlined,
                                color: navy,
                              ),
                            ),
                            title: Text(
                              _sentFolder
                                  ? 'To ${message.recipient}'
                                  : message.sender,
                              style: const TextStyle(
                                color: navy,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 7),
                              child: Text(
                                '${message.subject}\n${dateText(message.sentAt)}',
                                style: const TextStyle(height: 1.45),
                              ),
                            ),
                            trailing: busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : message.isRead || _sentFolder
                                ? null
                                : const _StatusPill(
                                    label: 'New',
                                    color: Color(0xFF427A9B),
                                  ),
                          ),
                          );
                        },
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _compose() async {
    final recipient = TextEditingController();
    final subject = TextEditingController();
    final body = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final sent = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Send a message'),
        content: SizedBox(
          width: 440,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: recipient,
                  decoration: inputStyle(
                    widget.isStaff ? 'Student email' : 'Librarian/Admin email',
                    Icons.alternate_email,
                  ),
                  validator: (value) => value == null || !value.contains('@')
                      ? 'Enter a student email'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: subject,
                  decoration: inputStyle('Subject', Icons.subject_rounded),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a subject'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: body,
                  minLines: 3,
                  maxLines: 5,
                  decoration: inputStyle(
                    'Write your message',
                    Icons.message_outlined,
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a message'
                      : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: primaryButton(),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (sent == true) {
      try {
        final response = await _api.post(
          '/messages',
          accessToken: widget.accessToken,
          body: {
            'recipient_email': recipient.text.trim(),
            'subject': subject.text.trim(),
            'body': body.text.trim(),
          },
        );
        if (response is! Map<String, dynamic>) {
          throw const LibraryApiException(
            'The backend did not confirm the message.',
          );
        }
        LibraryMessage.fromJson(
          response,
          currentUserEmail: widget.userEmail,
        );
        if (_sentFolder) await _loadMessages();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Message sent and saved.')),
          );
        }
      } on LibraryApiException catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not send message: ${error.message}')),
          );
        }
      }
    }
    recipient.dispose();
    subject.dispose();
    body.dispose();
  }
}

class SettingsPage extends StatefulWidget {
  final String name;
  final String username;
  final String email;
  final String role;
  final String? accessToken;
  final Uint8List? profilePhoto;
  final String? profilePhotoFileId;
  final Future<void> Function(Uint8List bytes, String filename)
  onProfilePhotoChanged;
  final Future<void> Function() onProfilePhotoRemoved;
  final Future<void> Function(String currentPassword, String newPassword)
  onChangePassword;
  final Future<void> Function() onLogout;

  const SettingsPage({
    super.key,
    required this.name,
    required this.username,
    required this.email,
    required this.role,
    required this.accessToken,
    required this.profilePhoto,
    required this.profilePhotoFileId,
    required this.onProfilePhotoChanged,
    required this.onProfilePhotoRemoved,
    required this.onChangePassword,
    required this.onLogout,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final LibraryApi _api = LibraryApi();
  bool? dueReminders;
  bool? activityUpdates;
  bool _preferencesLoading = true;
  bool _savingPreferences = false;
  bool _savingPhoto = false;
  bool _hasSavedProfilePhoto = false;
  String? _preferencesError;
  late Uint8List? profilePhoto;

  @override
  void initState() {
    super.initState();
    profilePhoto = widget.profilePhoto;
    _hasSavedProfilePhoto = widget.profilePhotoFileId != null;
    unawaited(_loadPreferences());
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    final accessToken = widget.accessToken;
    if (accessToken == null) {
      if (mounted) {
        setState(() {
          _preferencesError = 'Sign in to load notification preferences.';
          _preferencesLoading = false;
        });
      }
      return;
    }
    try {
      final response = await _api.get(
        '/notification-preferences',
        accessToken: accessToken,
      );
      if (response is! Map<String, dynamic> ||
          response['due_reminders_enabled'] is! bool ||
          response['activity_updates_enabled'] is! bool) {
        throw const LibraryApiException(
          'The backend returned invalid notification preferences.',
        );
      }
      if (mounted) {
        setState(() {
          dueReminders = response['due_reminders_enabled'] as bool;
          activityUpdates = response['activity_updates_enabled'] as bool;
          _preferencesError = null;
        });
      }
    } on LibraryApiException catch (error) {
      if (mounted) setState(() => _preferencesError = error.message);
    } finally {
      if (mounted) setState(() => _preferencesLoading = false);
    }
  }

  Future<void> _savePreferences({
    bool? dueRemindersValue,
    bool? activityUpdatesValue,
  }) async {
    final accessToken = widget.accessToken;
    final dueValue = dueRemindersValue ?? dueReminders;
    final activityValue = activityUpdatesValue ?? activityUpdates;
    if (accessToken == null || dueValue == null || activityValue == null) {
      return;
    }
    setState(() => _savingPreferences = true);
    try {
      final response = await _api.put(
        '/notification-preferences',
        accessToken: accessToken,
        body: {
          'due_reminders_enabled': dueValue,
          'activity_updates_enabled': activityValue,
        },
      );
      if (response is! Map<String, dynamic> ||
          response['due_reminders_enabled'] is! bool ||
          response['activity_updates_enabled'] is! bool) {
        throw const LibraryApiException(
          'The backend did not confirm notification preferences.',
        );
      }
      if (mounted) {
        setState(() {
          dueReminders = response['due_reminders_enabled'] as bool;
          activityUpdates = response['activity_updates_enabled'] as bool;
          _preferencesError = null;
        });
      }
    } on LibraryApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not save notification preference: ${error.message}'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingPreferences = false);
    }
  }

  Future<void> _removePhoto() async {
    setState(() => _savingPhoto = true);
    try {
      await widget.onProfilePhotoRemoved();
      if (mounted) {
        setState(() {
          profilePhoto = null;
          _hasSavedProfilePhoto = false;
        });
      }
    } on LibraryApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not remove photo: ${error.message}')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingPhoto = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.all(16),
                  leading: ProfilePhoto(bytes: profilePhoto, radius: 26),
                  title: Text(
                    widget.name,
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text('${widget.role} · ${widget.email}'),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      TextButton(
                        onPressed: _savingPhoto ? null : _choosePhoto,
                        child: const Text('Change photo'),
                      ),
                      if (_hasSavedProfilePhoto)
                        IconButton(
                          tooltip: 'Remove saved photo',
                          onPressed: _savingPhoto ? null : _removePhoto,
                          icon: _savingPhoto
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.delete_outline),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const _SettingsHeading(title: 'Account & security'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.lock_outline_rounded),
                      title: const Text('Change password'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _changePassword,
                    ),
                    const Divider(height: 1, indent: 56),
                    ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: const Text('Privacy and security'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _showInfo(
                        'Privacy and security',
                        'Your identity, account role, library records, files, and notification preferences are managed by authenticated backend APIs.',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const _SettingsHeading(title: 'Notifications'),
              Card(
                child: Column(
                  children: [
                    if (_preferencesLoading)
                      const LinearProgressIndicator(),
                    if (_preferencesError != null)
                      ListTile(
                        leading: const Icon(
                          Icons.error_outline,
                          color: Colors.red,
                        ),
                        title: const Text(
                          'Could not load notification preferences',
                        ),
                        subtitle: Text(_preferencesError!),
                        trailing: IconButton(
                          tooltip: 'Retry',
                          onPressed: _loadPreferences,
                          icon: const Icon(Icons.refresh),
                        ),
                      ),
                    SwitchListTile(
                      secondary: const Icon(Icons.event_available_outlined),
                      title: const Text('Due date reminders'),
                      subtitle: const Text('Backend reminders for due dates'),
                      value: dueReminders ?? false,
                      onChanged:
                          _preferencesLoading ||
                              _savingPreferences ||
                              _preferencesError != null
                          ? null
                          : (value) => _savePreferences(
                              dueRemindersValue: value,
                            ),
                    ),
                    const Divider(height: 1, indent: 56),
                    SwitchListTile(
                      secondary: const Icon(
                        Icons.notifications_active_outlined,
                      ),
                      title: const Text('Library activity'),
                      subtitle: const Text('Backend borrowing and return updates'),
                      value: activityUpdates ?? false,
                      onChanged:
                          _preferencesLoading ||
                              _savingPreferences ||
                              _preferencesError != null
                          ? null
                          : (value) => _savePreferences(
                              activityUpdatesValue: value,
                            ),
                    ),
                  ],
                ),
              ),
              if (widget.role.toLowerCase() == 'librarian') ...[
                const SizedBox(height: 18),
                const _SettingsHeading(title: 'Borrowing preferences'),
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.calendar_month_outlined),
                    title: Text('Default borrowing duration'),
                    subtitle: Text(
                      'Due dates are calculated by the library backend.',
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              const _SettingsHeading(title: 'About'),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('About the app'),
                  subtitle: const Text(
                    'School Library Management System',
                  ),
                  onTap: () => _showInfo(
                    'School Library Management System',
                    'Browse books, manage borrowing records, and communicate with the library using saved backend data.',
                  ),
                ),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () => _confirmLogout(context),
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Log out'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFD34F55),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  side: const BorderSide(color: Color(0xFFD34F55)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _choosePhoto() async {
    final result = await FilePicker.pickFiles(type: FileType.image);
    if (result.isEmpty) return;
    final bytes = await result.single.readAsBytes();
    if (!mounted) return;
    final confirmed = await confirmPhotoSelection(context, bytes);
    if (confirmed != null && mounted) {
      setState(() => _savingPhoto = true);
      try {
        await widget.onProfilePhotoChanged(confirmed, result.single.name);
        if (mounted) {
          setState(() {
            profilePhoto = confirmed;
            _hasSavedProfilePhoto = true;
          });
        }
      } on LibraryApiException catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not save photo: ${error.message}')),
          );
        }
      } finally {
        if (mounted) setState(() => _savingPhoto = false);
      }
    }
  }

  Future<void> _changePassword() async {
    final currentPassword = TextEditingController();
    final password = TextEditingController();
    final confirmation = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final updated = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Change password'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: currentPassword,
                obscureText: true,
                decoration: inputStyle('Current password', Icons.lock_outline),
                validator: (value) => value == null || value.isEmpty
                    ? 'Enter your current password'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: password,
                obscureText: true,
                decoration: inputStyle('New password', Icons.lock_outline),
                validator: (value) {
                  return value == null || value.length < 12
                      ? 'Use at least 12 characters'
                      : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: confirmation,
                obscureText: true,
                decoration: inputStyle('Confirm new password', Icons.lock),
                validator: (value) =>
                    value != password.text ? 'Passwords do not match' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: primaryButton(),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Update password'),
          ),
        ],
      ),
    );
    if (updated == true) {
      try {
        await widget.onChangePassword(currentPassword.text, password.text);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Password updated securely.'),
            ),
          );
        }
      } on BackendAuthException catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.message)));
        }
      } on StateError catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.message)));
        }
      }
    }
    currentPassword.dispose();
    password.dispose();
    confirmation.dispose();
  }

  void _showInfo(String title, String message) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log out'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: primaryButton(),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed == true) await widget.onLogout();
  }
}

class _SettingsHeading extends StatelessWidget {
  final String title;

  const _SettingsHeading({required this.title});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      title,
      style: const TextStyle(
        color: navy,
        fontWeight: FontWeight.w800,
        fontSize: 16,
      ),
    ),
  );
}

class BookCover extends StatelessWidget {
  final Book book;
  final double height;
  final double? width;
  final bool compact;
  final String? accessToken;

  const BookCover({
    super.key,
    required this.book,
    required this.height,
    this.width,
    this.compact = false,
    this.accessToken,
  });

  @override
  Widget build(BuildContext context) {
    if (book.coverBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: width,
          height: height,
          child: Image.memory(book.coverBytes!, fit: BoxFit.cover),
        ),
      );
    }
    if (book.coverFileId != null && accessToken != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: width,
          height: height,
          child: Image.network(
            '$libraryApiBaseUrl/files/${Uri.encodeComponent(book.coverFileId!)}',
            headers: {'Authorization': 'Bearer $accessToken'},
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => _coverPlaceholder(),
          ),
        ),
      );
    }
    return _coverPlaceholder();
  }

  Widget _coverPlaceholder() {
    final palettes = switch (book.category.toLowerCase()) {
      'science' => const [Color(0xFF197C8D), Color(0xFF50B5AE)],
      'history' => const [Color(0xFF8A542F), Color(0xFFD39556)],
      'technology' => const [Color(0xFF344A80), Color(0xFF6D88C1)],
      'education' => const [Color(0xFF557A50), Color(0xFF94B879)],
      _ => const [Color(0xFF773C65), Color(0xFFC16E8D)],
    };
    return Container(
      width: width,
      height: height,
      padding: EdgeInsets.all(compact ? 5 : 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: palettes,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: palettes.first.withValues(alpha: .18),
            blurRadius: 8,
            offset: const Offset(2, 4),
          ),
        ],
      ),
      child: compact
          ? const Icon(Icons.menu_book_rounded, color: Colors.white, size: 20)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.auto_stories_rounded, color: Colors.white70),
                const Spacer(),
                Text(
                  book.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Container(height: 1, color: Colors.white54),
                const SizedBox(height: 4),
                Text(
                  book.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 9),
                ),
              ],
            ),
    );
  }
}

class ProfilePhoto extends StatelessWidget {
  final Uint8List? bytes;
  final double radius;
  final Color? placeholderColor;
  final Color? iconColor;

  const ProfilePhoto({
    super.key,
    required this.bytes,
    required this.radius,
    this.placeholderColor,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: placeholderColor ?? paleBlue,
      backgroundImage: bytes == null ? null : MemoryImage(bytes!),
      child: bytes == null
          ? Icon(
              Icons.person_outline_rounded,
              color: iconColor ?? navy,
              size: radius,
            )
          : null,
    );
  }
}

class PdfReaderPage extends StatefulWidget {
  final Book book;
  final String? accessToken;

  const PdfReaderPage({super.key, required this.book, this.accessToken});

  @override
  State<PdfReaderPage> createState() => _PdfReaderPageState();
}

class _PdfReaderPageState extends State<PdfReaderPage> {
  final LibraryApi _api = LibraryApi();
  Uint8List? _bytes;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _bytes = widget.book.pdfBytes;
    if (_bytes == null) _loadPdf();
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _loadPdf() async {
    final fileId = widget.book.pdfFileId;
    final accessToken = widget.accessToken;
    if (fileId == null || accessToken == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bytes = await _api.downloadFile(fileId, accessToken: accessToken);
      if (mounted) setState(() => _bytes = bytes);
    } on LibraryApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.book.title),
        actions: [
          if (bytes != null || widget.book.pdfName != null)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  widget.book.pdfName ?? 'PDF book',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
        ],
      ),
      body: bytes == null
          ? Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : _error != null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _loadPdf,
                          child: const Text('Try again'),
                        ),
                      ],
                    )
                  : const _EmptyPanel(
                      icon: Icons.picture_as_pdf_outlined,
                      message:
                          'This book is not available for online reading yet.',
                    ),
            )
          : SfPdfViewer.memory(bytes),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .11),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
    ),
  );
}

class _EmptyPanel extends StatelessWidget {
  final IconData icon;
  final String message;

  const _EmptyPanel({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 42, color: sky),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.blueGrey),
          ),
        ],
      ),
    ),
  );
}

// ================= PROFILE =================

class ProfileTab extends StatelessWidget {
  final String name, username, email, role;
  final Future<void> Function() onLogout;
  final Uint8List? profilePhoto;
  final String? profilePhotoFileId;
  final Future<void> Function(Uint8List bytes, String filename)
  onProfilePhotoChanged;
  final Future<void> Function() onProfilePhotoRemoved;
  final VoidCallback onNotifications;
  final VoidCallback onMessages;
  final VoidCallback onSettings;

  const ProfileTab({
    super.key,
    required this.name,
    required this.username,
    required this.email,
    required this.role,
    required this.onLogout,
    required this.profilePhoto,
    required this.profilePhotoFileId,
    required this.onProfilePhotoChanged,
    required this.onProfilePhotoRemoved,
    required this.onNotifications,
    required this.onMessages,
    required this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My profile')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          ProfilePhoto(bytes: profilePhoto, radius: 43),
                          IconButton.filled(
                            tooltip: 'Change photo',
                            onPressed: () => _pickProfilePhoto(context),
                            icon: const Icon(Icons.edit_rounded, size: 16),
                            style: IconButton.styleFrom(
                              backgroundColor: sky,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(30, 30),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (profilePhotoFileId != null)
                        TextButton.icon(
                          onPressed: () => _removeProfilePhoto(context),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Remove photo'),
                        ),
                      const SizedBox(height: 14),
                      Text(
                        name,
                        style: const TextStyle(
                          color: navy,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 5),
                      _StatusPill(label: role, color: navy),
                      const SizedBox(height: 18),
                      _profileInfo(Icons.alternate_email, 'Username', username),
                      _profileInfo(
                        Icons.email_outlined,
                        'Email address',
                        email,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const _SettingsHeading(title: 'Your library account'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.mark_email_unread_outlined),
                      title: const Text('Messages'),
                      subtitle: const Text(
                        'View and send saved messages',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: onMessages,
                    ),
                    const Divider(height: 1, indent: 56),
                    ListTile(
                      leading: const Icon(Icons.notifications_none_rounded),
                      title: const Text('Notifications'),
                      subtitle: const Text(
                        'Borrowing updates and due reminders',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: onNotifications,
                    ),
                    const Divider(height: 1, indent: 56),
                    ListTile(
                      leading: const Icon(Icons.settings_outlined),
                      title: const Text('Settings'),
                      subtitle: const Text('Preferences, security and about'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: onSettings,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Log out'),
                      content: const Text('Are you sure you want to log out?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancel'),
                        ),
                        ElevatedButton(
                          style: primaryButton(),
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Log out'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) await onLogout();
                },
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Log out'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFD34F55),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  side: const BorderSide(color: Color(0xFFD34F55)),
                ),
              ),
              const SizedBox(height: 10),
              const Center(
                child: Text(
                  'School Library Management System',
                  style: TextStyle(color: Colors.blueGrey, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _profileInfo(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, color: Colors.blueGrey, size: 18),
          const SizedBox(width: 9),
          Text('$label  ', style: const TextStyle(color: Colors.blueGrey)),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(color: navy, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickProfilePhoto(BuildContext context) async {
    final result = await FilePicker.pickFiles(type: FileType.image);
    if (result.isEmpty) return;
    final bytes = await result.single.readAsBytes();
    if (!context.mounted) return;
    final confirmed = await confirmPhotoSelection(context, bytes);
    if (confirmed == null) return;
    try {
      await onProfilePhotoChanged(confirmed, result.single.name);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile photo saved.')),
        );
      }
    } on LibraryApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save photo: ${error.message}')),
        );
      }
    }
  }

  Future<void> _removeProfilePhoto(BuildContext context) async {
    try {
      await onProfilePhotoRemoved();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile photo removed.')),
        );
      }
    } on LibraryApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not remove photo: ${error.message}')),
        );
      }
    }
  }
}

// ================= SHARED STYLES & HELPERS =================

const fieldLabel = TextStyle(color: navy, fontWeight: FontWeight.w600);

InputDecoration inputStyle(String hint, IconData icon) {
  return InputDecoration(
    hintText: hint,
    prefixIcon: Icon(icon, color: navy),
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: Colors.grey.shade300),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: sky, width: 2),
    ),
  );
}

ButtonStyle primaryButton() {
  return ElevatedButton.styleFrom(
    backgroundColor: navy,
    foregroundColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  );
}

String dateText(DateTime date) {
  final d = date.day.toString().padLeft(2, '0');
  final m = date.month.toString().padLeft(2, '0');
  return '$d/$m/${date.year}';
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

Future<Uint8List?> confirmPhotoSelection(
  BuildContext context,
  Uint8List bytes,
) {
  return showDialog<Uint8List>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Preview profile photo'),
      content: Image.memory(bytes, height: 220, width: 220, fit: BoxFit.cover),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: primaryButton(),
          onPressed: () => Navigator.pop(dialogContext, bytes),
          child: const Text('Save photo'),
        ),
      ],
    ),
  );
}
