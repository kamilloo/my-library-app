import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_library/main.dart';
import 'package:my_library/models/book.dart';
import 'package:my_library/screens/offline_loans.dart';
import 'package:my_library/screens/owner_name_dialog.dart';
import 'package:my_library/screens/search_books_screen.dart';
import 'package:my_library/services/open_library_service.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'offline_loans_test.dart' show WidgetRepository, fixture;

class _ShellRepository extends WidgetRepository {
  @override
  Future<List<HistoryEntry>> history() async => [];
}

void configureViewport(WidgetTester tester, Size size) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..viewPadding = const FakeViewPadding(top: 30, left: 24, bottom: 28)
    ..padding = const FakeViewPadding(top: 30, left: 24, bottom: 28);
  addTearDown(tester.view.reset);
}

Widget testApp(Widget home, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      builder: (context, child) => MediaQuery(
        data:
            MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.6)),
        child: child!,
      ),
      home: home,
    );

void openKeyboard(WidgetTester tester) {
  tester.view
    ..viewInsets = const FakeViewPadding(bottom: 210)
    ..padding = const FakeViewPadding(top: 30, left: 24);
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('navigation and borrowed actions respect insets in $brightness',
        (tester) async {
      configureViewport(tester, const Size(320, 480));
      await tester.pumpWidget(testApp(
        LibraryShell(repository: _ShellRepository()),
        brightness: brightness,
      ));
      await tester.pump(const Duration(milliseconds: 300));
      final navContext = tester.element(find.byType(NavigationBar));
      expect(MediaQuery.viewPaddingOf(navContext).bottom, 28);
      for (final label in ['Moje książki', 'Historia', 'Pożyczone']) {
        final destination = find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(label),
        );
        expect(tester.getRect(destination).bottom, lessThanOrEqualTo(452),
            reason:
                '$label; nav ${tester.getRect(find.byType(NavigationBar))}; '
                'dest ${tester.getRect(destination)}');
        expect(tester.getRect(destination).left, greaterThanOrEqualTo(24));
        await tester.tap(destination);
        await tester.pump(const Duration(milliseconds: 300));
      }
      for (final label in ['Skanuj kod QR', 'Dodaj z SMS', 'Dodaj ręcznie']) {
        final action = find.text(label);
        await tester.scrollUntilVisible(action, 90,
            scrollable: find
                .descendant(
                  of: find.byType(BorrowedLoansScreen),
                  matching: find.byType(Scrollable),
                )
                .first);
        await tester.pump();
        expect(action.hitTestable(), findsOneWidget);
      }
      await tester.tap(find.text('Dodaj ręcznie'));
      await tester.pump(const Duration(milliseconds: 400));
      final save = find.text('Potwierdź i zapisz');
      await tester.scrollUntilVisible(save, 100,
          scrollable: find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first);
      await tester.pump();
      expect(save.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('short landscape keeps the add button compact and reachable',
      (tester) async {
    configureViewport(tester, const Size(480, 320));
    await tester.pumpWidget(
      testApp(LibraryShell(repository: _ShellRepository())),
    );
    await tester.pump();
    final add = find.byTooltip('Dodaj książkę');
    expect(tester.getSize(add), const Size(56, 56));
    expect(tester.getCenter(add).dx, greaterThan(240));
    expect(add.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('book details and lending work with the keyboard open',
      (tester) async {
    configureViewport(tester, const Size(320, 480));
    final repository = WidgetRepository();
    await tester.pumpWidget(
      testApp(BookDetailsScreen(book: repository.book, repository: repository)),
    );
    final lend = find.text('Wypożycz książkę');
    await tester.scrollUntilVisible(lend, 120);
    expect(lend.hitTestable(), findsOneWidget);
    await tester.tap(lend);
    await tester.pumpAndSettle();

    openKeyboard(tester);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Anna');
    await tester.pumpAndSettle();
    final noDate = find.text('Bez terminu zwrotu');
    final sheetScroll = find.descendant(
      of: find.byType(LendSheet),
      matching: find.byType(SingleChildScrollView),
    );
    await tester.ensureVisible(noDate);
    await tester.pumpAndSettle();
    expect(noDate.hitTestable(), findsOneWidget,
        reason: 'viewport ${tester.getRect(sheetScroll)}, '
            'checkbox ${tester.getRect(noDate)}');
    await tester.tap(noDate);
    await tester.pumpAndSettle();
    final next = find.text('Dalej — sprawdź dane');
    await tester.ensureVisible(next);
    await tester.pumpAndSettle();
    expect(tester.getRect(next).bottom, lessThan(270));
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
        find
            .widgetWithText(FilledButton, 'Potwierdź wypożyczenie')
            .hitTestable(),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner name has a tappable save action above the keyboard',
      (tester) async {
    configureViewport(tester, const Size(320, 480));
    String? saved;
    await tester.pumpWidget(testApp(Scaffold(
      body: Center(
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              saved = await showOwnerNameDialog(context, requiredName: true);
            },
            child: const Text('Otwórz'),
          ),
        ),
      ),
    )));
    await tester.tap(find.text('Otwórz'));
    await tester.pumpAndSettle();
    openKeyboard(tester);
    await tester.pumpAndSettle();
    final input = find.byType(TextFormField);
    await tester.ensureVisible(input);
    await tester.enterText(input, 'Anna Nowak');
    final save = find.text('Zapisz');
    expect(tester.getRect(save).bottom, lessThan(270));
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(saved, 'Anna Nowak');
    expect(tester.takeException(), isNull);
  });

  testWidgets('landscape search actions are reachable with the keyboard open',
      (tester) async {
    configureViewport(tester, const Size(480, 320));
    await tester.pumpWidget(
      testApp(SearchBooksScreen(service: OpenLibraryService())),
    );
    tester.view
      ..viewInsets = const FakeViewPadding(bottom: 144)
      ..padding = const FakeViewPadding(top: 30, left: 24);
    await tester.pumpAndSettle();
    final manual = find.text('Wpisz dane ręcznie');
    await tester.scrollUntilVisible(manual, 75,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first);
    await tester.pumpAndSettle();
    expect(manual.hitTestable(), findsOneWidget);
    expect(tester.getRect(manual).bottom, lessThanOrEqualTo(176));
    expect(tester.takeException(), isNull);
  });

  testWidgets('QR and close action stay inside the safe viewport',
      (tester) async {
    configureViewport(tester, const Size(320, 480));
    await tester.pumpWidget(testApp(LoanQrScreen(loan: fixture())));
    final qr = find.byType(QrImageView);
    await tester.scrollUntilVisible(qr, 100);
    final close = find.text('Zamknij');
    await tester.scrollUntilVisible(close, 100);
    expect(tester.getRect(qr).left, greaterThanOrEqualTo(24));
    expect(tester.getRect(qr).bottom, lessThan(tester.getRect(close).top));
    expect(tester.getRect(close).bottom, lessThanOrEqualTo(452));
    expect(close.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
