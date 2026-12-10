import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:frontend/library_api.dart';
import 'package:frontend/main.dart';

void main() {
  test('borrowing overdue status is taken from the backend response', () {
    final borrowing = Loan.fromJson({
      'borrowing_id': 9,
      'user_id': 4,
      'book_id': 2,
      'borrowing_date': '2026-01-01T10:00:00Z',
      'due_date': '2030-01-01T10:00:00Z',
      'returned_date': null,
      'status': 'Borrowed',
      'borrower_name': 'Student',
      'borrower_email': 'student@school.edu',
      'book_title': 'Test Book',
      'is_overdue': true,
    });

    expect(borrowing.id, 9);
    expect(borrowing.isOverdue, isTrue);
  });

  testWidgets('shows the library welcome screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(home: WelcomePage(onLogin: (_) async {}, sessionError: null)),
    );

    expect(find.text('SCHOOL LIBRARY'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
  });

  testWidgets('registration offers Student and Librarian choices', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(MaterialApp(home: AuthPage(onLogin: (_) async {})));
    await tester.pump();
    await tester.tap(find.text("Don't have an account? Create Account"));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Full Name'), findsOneWidget);
    expect(find.text('Email Address'), findsOneWidget);
    expect(find.byKey(const ValueKey('registration-name')), findsOneWidget);
    expect(find.byKey(const ValueKey('registration-email')), findsOneWidget);
    expect(find.byKey(const ValueKey('registration-student')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('registration-librarian')),
      findsOneWidget,
    );
    expect(find.text('Admin'), findsNothing);
  });

  testWidgets(
    'registration accepts normal email but requires a strong password',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(home: AuthPage(onLogin: (_) async {})),
      );
      await tester.pump();
      await tester.tap(find.text("Don't have an account? Create Account"));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(
        find.byKey(const ValueKey('registration-name')),
        'Test Student',
      );
      await tester.enterText(
        find.byKey(const ValueKey('registration-email')),
        'student@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey('account-password')),
        'password',
      );
      await tester.enterText(
        find.byKey(const ValueKey('registration-confirm-password')),
        'password',
      );
      final createButton = find.widgetWithText(
        ElevatedButton,
        'Create Account',
      );
      await tester.ensureVisible(createButton);
      await tester.pumpAndSettle();
      await tester.tap(createButton);
      await tester.pumpAndSettle();

      expect(
        find.text('Use at least one letter and one number'),
        findsOneWidget,
      );
    },
  );

  testWidgets('forgot password supports admin-approved token reset', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ForgotPasswordPage()));
    expect(find.text('Submit Recovery Request'), findsOneWidget);
    expect(find.byKey(const ValueKey('recovery-email')), findsOneWidget);

    await tester.tap(find.text('I already have an Admin-issued token'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('recovery-token')), findsOneWidget);
    expect(find.byKey(const ValueKey('recovery-password')), findsOneWidget);
    expect(find.text('Reset Password'), findsOneWidget);
  });

  testWidgets('student dashboard has no librarian-access request action', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LibraryShell(
          role: 'Student',
          username: '1',
          email: 'student@school.edu',
          name: 'Demo Student',
          accessToken: null,
          isOwner: false,
          onLogout: () async {},
          onChangePassword: (currentPassword, newPassword) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Request librarian access'), findsNothing);
    expect(find.text('YOUR READING SPACE'), findsOneWidget);
  });

  testWidgets('librarian can add a book with a custom category', (
    WidgetTester tester,
  ) async {
    var categoryId = 0;
    var bookId = 0;
    final categories = <Map<String, dynamic>>[];
    final books = <Map<String, dynamic>>[];
    final api = LibraryApi(
      client: MockClient((request) async {
        if (request.method == 'GET' && request.url.path == '/categories') {
          return http.Response(jsonEncode(categories), 200);
        }
        if (request.method == 'GET' && request.url.path == '/books') {
          return http.Response(jsonEncode(books), 200);
        }
        if (request.method == 'GET' && request.url.path == '/borrowings') {
          return http.Response('[]', 200);
        }
        if (request.method == 'POST' && request.url.path == '/categories') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final category = {
            'category_id': ++categoryId,
            'category_name': body['category_name'],
            'description': body['description'],
          };
          categories.add(category);
          return http.Response(jsonEncode(category), 201);
        }
        if (request.method == 'POST' && request.url.path == '/books') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final book = {
            'book_id': ++bookId,
            'category_id': body['category_id'],
            'title': body['title'],
            'author': body['author'],
            'isbn': body['isbn'],
            'description': body['description'],
            'quantity': body['quantity'],
            'available_quantity': body['quantity'],
            'created_at': '2026-01-01T10:00:00Z',
            'cover_file_id': null,
            'pdf_file_id': null,
          };
          books.add(book);
          return http.Response(jsonEncode(book), 201);
        }
        return http.Response(
          jsonEncode({'detail': 'Unexpected test request ${request.url.path}'}),
          404,
        );
      }),
    );
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: LibraryShell(
          role: 'Librarian',
          username: 'librarian',
          email: 'librarian@school.edu',
          name: 'Library Staff',
          accessToken: 'test-token',
          api: api,
          isOwner: false,
          onLogout: () async {},
          onChangePassword: (currentPassword, newPassword) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Books').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add book'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(6));
    await tester.enterText(fields.at(0), 'Custom Category Book');
    await tester.enterText(fields.at(1), 'Test Author');
    await tester.enterText(fields.at(2), 'A category I typed');
    await tester.enterText(fields.at(5), '2');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add Book'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'Custom Category Book',
    );
    await tester.pumpAndSettle();

    expect(find.text('Custom Category Book'), findsWidgets);
    expect(find.text('A category I typed'), findsWidgets);
  });
}
