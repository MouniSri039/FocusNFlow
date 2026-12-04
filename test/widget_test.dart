import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/auth/auth_screen.dart';
import 'package:focus_n_flow/features/auth/welcome_screen.dart';

void main() {
  testWidgets('Welcome screen displays core features', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: WelcomeScreen()));

    expect(find.text('FocusNFlow'), findsOneWidget);
    expect(find.text('Smart Study Planner'), findsOneWidget);
    expect(find.text('Campus Collaboration'), findsOneWidget);
    expect(find.text('Focused Study Sessions'), findsOneWidget);
  });

  testWidgets('Authentication screen displays login controls', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));

    expect(find.text('Welcome back!'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
  });

  testWidgets('Empty login form displays validation errors', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));

    await tester.ensureVisible(find.text('Sign in'));
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
  });

  testWidgets('User can switch to registration', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));

    final button = find.text('New to FocusNFlow? Create account');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Full name'), findsOneWidget);
  });
}
