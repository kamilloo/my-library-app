import 'dart:async';

import 'screens/supporter_badge.dart';
import 'screens/tutorial_screen.dart';
import 'services/google_play_supporter_store.dart';
import 'services/supporter_billing.dart';
import 'screens/owner_name_dialog.dart';
import 'services/tutorial_preferences.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/library_repository.dart';
import 'services/library_backup.dart';
import 'services/local_reminder_notifications.dart';
import 'screens/return_reminder_settings.dart';
import 'screens/return_date_section.dart';
import 'screens/route_list_padding.dart';
import 'models/book.dart';
import 'models/genre.dart';
import 'screens/genres.dart';
import 'screens/main_screen_header.dart';
import 'models/isbn.dart';
import 'models/open_library_search.dart';
import 'screens/search_books_screen.dart';
import 'models/return_date.dart';
import 'services/open_library_service.dart';
import 'screens/scan_book_screen.dart';
import 'screens/offline_loans.dart';
import 'screens/loan_messaging.dart';
import 'screens/book_cover.dart';
import 'screens/book_history_section.dart';
import 'services/cover_picker.dart';
import 'services/cover_storage.dart';
import 'package:image_picker/image_picker.dart';

const _lightSurfaceOverlay = SystemUiOverlayStyle(
  statusBarBrightness: Brightness.light,
  statusBarIconBrightness: Brightness.dark,
);

final _libraryTheme = _buildLibraryTheme();

ThemeData _buildLibraryTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xff0755a3),
    surface: const Color(0xfff5f9ff),
  ).copyWith(
    primary: const Color(0xffa34200),
    onPrimary: Colors.white,
    primaryContainer: const Color(0xffffddbb),
    onPrimaryContainer: const Color(0xff542000),
    secondary: const Color(0xff20548b),
    onSecondary: Colors.white,
    secondaryContainer: const Color(0xffd8e9ff),
    onSecondaryContainer: const Color(0xff12375d),
    surfaceContainerLowest: const Color(0xfffcfdff),
    surfaceContainerLow: const Color(0xffeef5ff),
    surfaceContainer: const Color(0xffe7f0fc),
    surfaceContainerHigh: const Color(0xffdfeaf8),
  );

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surfaceContainerLow,
      foregroundColor: scheme.onSurface,
      systemOverlayStyle: _lightSurfaceOverlay,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.primaryContainer,
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
          )),
    ),
    chipTheme: ChipThemeData(
      selectedColor: scheme.primaryContainer,
      secondarySelectedColor: scheme.primaryContainer,
      checkmarkColor: scheme.onPrimaryContainer,
      labelStyle: TextStyle(color: scheme.onSurface),
      secondaryLabelStyle: TextStyle(color: scheme.onPrimaryContainer),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLow,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainer,
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLowest,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
    ),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    MobileScannerPlatform.instance
      ..setWebBarcodeReader(WebBarcodeReader.zxingJs)
      ..setBarcodeLibraryScriptUrl('zxing.min.js');
  } else if (defaultTargetPlatform == TargetPlatform.android) {
    try {
      await LibraryBackup().recoverCovers(startup: true);
    } catch (_) {
      // Cover cleanup is retryable. SQLite is still the source of truth.
    }
  }
  runApp(SupporterBillingScope.forApp(
    createBilling: () => SupporterBilling(GooglePlaySupporterStore()),
    child: const MyLibraryApp(),
  ));
}

class MyLibraryApp extends StatelessWidget {
  const MyLibraryApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'ZmojejBiblioteki',
        locale: const Locale('pl'),
        supportedLocales: const [Locale('pl')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        debugShowCheckedModeBanner: false,
        theme: _libraryTheme,
        home: kIsWeb || defaultTargetPlatform == TargetPlatform.android
            ? TutorialGate(
                preferences: LocalTutorialPreferences(),
                repository: LibraryRepository(),
                libraryBuilder: (_) => const LibraryShell(),
              )
            : const LibraryShell(),
      );
}

class LibraryShell extends StatefulWidget {
  const LibraryShell({this.repository, super.key});

  final LibraryRepository? repository;

  @override
  State<LibraryShell> createState() => _LibraryShellState();
}

class _LibraryShellState extends State<LibraryShell>
    with WidgetsBindingObserver {
  late final repository = widget.repository ??
      LibraryRepository(reminders: kIsWeb ? null : libraryReturnReminders);

  Future<void> refreshReminders() async {
    try {
      await repository.reminders?.reconcile();
    } catch (error) {
      if (kDebugMode) debugPrint('Reminder synchronization deferred: $error');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refreshReminders());
  }

  @override
  void dispose() {
    LibraryBackup.revision.removeListener(libraryRestored);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  int index = 0;
  int refreshKey = 0;
  int restoredRevision = 0;

  void libraryRestored() => setState(() => restoredRevision++);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LibraryBackup.revision.addListener(libraryRestored);
    unawaited(refreshReminders());
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      WidgetsBinding.instance.addPostFrameCallback((_) => recoverCover());
    }
  }

  Future<void> recoverCover() async {
    final picker = CoverPicker();
    var handedOff = false;
    try {
      final recovered = await picker.recover();
      if (recovered == null || !mounted) return;
      final result = Navigator.push<bool>(
          context,
          MaterialPageRoute(
              builder: (_) => AddBookScreen(
                  repository: repository,
                  initialCover: recovered,
                  coverPicker: picker)));
      // The form now owns cleanup, including an in-flight save after back.
      handedOff = true;
      final added = await result;
      if (added == true && mounted) setState(() => refreshKey++);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Nie udało się odzyskać zdjęcia. Wybierz okładkę ponownie.')));
      }
    } finally {
      if (!handedOff) await picker.releaseExcept();
    }
  }

  Future<void> openAdd() async {
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => AddBookScreen(repository: repository)),
    );
    if (added == true) setState(() => refreshKey++);
  }

  @override
  Widget build(BuildContext context) {
    final shortViewport = MediaQuery.sizeOf(context).height < 480;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? const SystemUiOverlayStyle(
              statusBarBrightness: Brightness.dark,
              statusBarIconBrightness: Brightness.light,
            )
          : _lightSurfaceOverlay,
      child: Scaffold(
        body: SafeArea(
          child: IndexedStack(
            key: ValueKey(restoredRevision),
            index: index,
            children: [
              LibraryScreen(
                  refreshRevision: refreshKey, repository: repository),
              HistoryScreen(
                  active: index == 1,
                  refreshRevision: refreshKey,
                  repository: repository),
              BorrowedLoansScreen(repository: repository),
            ],
          ),
        ),
        floatingActionButton: index == 2
            ? null
            : shortViewport
                ? FloatingActionButton(
                    onPressed: openAdd,
                    tooltip: 'Dodaj książkę',
                    child: const Icon(Icons.add),
                  )
                : FloatingActionButton.large(
                    onPressed: openAdd,
                    tooltip: 'Dodaj książkę',
                    child: const Icon(Icons.add),
                  ),
        floatingActionButtonLocation: shortViewport
            ? FloatingActionButtonLocation.endFloat
            : FloatingActionButtonLocation.centerFloat,
        bottomNavigationBar: NavigationBar(
          maintainBottomViewPadding: true,
          height: MediaQuery.textScalerOf(context).scale(80).clamp(80, 128),
          selectedIndex: index,
          onDestinationSelected: (value) {
            FocusScope.of(context).unfocus();
            setState(() => index = value);
          },
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.local_library_outlined),
                selectedIcon: Icon(Icons.local_library),
                label: 'Moje książki'),
            NavigationDestination(
                icon: Icon(Icons.history_outlined),
                selectedIcon: Icon(Icons.history),
                label: 'Historia'),
            NavigationDestination(
                icon: Icon(Icons.move_to_inbox_outlined), label: 'Pożyczone'),
          ],
        ),
      ),
    );
  }
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen(
      {required this.repository, this.refreshRevision = 0, super.key});
  final int refreshRevision;
  final LibraryRepository repository;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String query = '';
  BookStatus? filter;
  String? genreFilter;
  bool alphabetical = false;
  late Future<List<Book>> collection = widget.repository.books();

  Future<void> reload() async {
    final next = widget.repository.books();
    setState(() {
      collection = next;
    });
    try {
      await next;
    } catch (_) {
      // The FutureBuilder displays the error.
    }
  }

  @override
  void initState() {
    super.initState();
    widget.repository.genreChanges.addListener(registryChanged);
  }

  @override
  void didUpdateWidget(covariant LibraryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      oldWidget.repository.genreChanges.removeListener(registryChanged);
      widget.repository.genreChanges.addListener(registryChanged);
    }
    if (oldWidget.repository != widget.repository ||
        oldWidget.refreshRevision != widget.refreshRevision) {
      collection = widget.repository.books();
    }
  }

  void registryChanged() {
    final change = widget.repository.genreChanges.value;
    setState(() {
      collection = widget.repository.books();
      if (genreFilter != null && genreFilter == change?.before) {
        genreFilter = change?.after;
      }
    });
  }

  @override
  void dispose() {
    widget.repository.genreChanges.removeListener(registryChanged);
    super.dispose();
  }

  Future<void> openBook(Book book) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            BookDetailsScreen(book: book, repository: widget.repository),
      ),
    );
    if (mounted) await reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Book>>(
        future: collection,
        builder: (context, snapshot) {
          final books = (snapshot.data ?? const <Book>[]).where((book) {
            final text = normalizeMainSearch('${book.title} ${book.author}');
            return text.contains(query) &&
                (filter == null || book.status == filter) &&
                (genreFilter == null || book.genre == genreFilter);
          }).toList();
          if (alphabetical) books.sort((a, b) => a.title.compareTo(b.title));
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: mainScreenPadding,
              children: [
                MainScreenHeader(
                  title: 'Moje książki',
                  onSearchChanged: (value) =>
                      setState(() => query = normalizeMainSearch(value)),
                  searchActions: [
                    IconButton(
                      icon: const Icon(Icons.sort),
                      tooltip: alphabetical
                          ? 'Sortuj według ostatnio dodanych'
                          : 'Sortuj A–Z',
                      onPressed: () =>
                          setState(() => alphabetical = !alphabetical),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    FilterChip(
                        label: const Text('Wszystkie'),
                        selected: filter == null,
                        onSelected: (_) => setState(() => filter = null)),
                    FilterChip(
                        label: const Text('Dostępne'),
                        selected: filter == BookStatus.available,
                        onSelected: (_) =>
                            setState(() => filter = BookStatus.available)),
                    FilterChip(
                        label: const Text('Wypożyczone'),
                        selected: filter == BookStatus.borrowed,
                        onSelected: (_) =>
                            setState(() => filter = BookStatus.borrowed)),
                    FilterChip(
                        label: const Text('Oddane na stałe'),
                        selected: filter == BookStatus.given,
                        onSelected: (_) =>
                            setState(() => filter = BookStatus.given)),
                  ],
                ),
                GenreSelector(
                    repository: widget.repository,
                    value: genreFilter,
                    filter: true,
                    onChanged: (value) => setState(() => genreFilter = value)),
                if (snapshot.hasError)
                  const Text('Nie udało się odczytać książek.')
                else if (!snapshot.hasData)
                  const LinearProgressIndicator()
                else if (books.isEmpty)
                  const _EmptyState()
                else
                  ...books.map((book) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: BookCard(
                          book: book,
                          onTap: () => openBook(book),
                        ),
                      )),
              ],
            ),
          );
        },
      );
}

class BookCard extends StatelessWidget {
  const BookCard({required this.book, required this.onTap, super.key});
  final Book book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              _BookCover(book: book, width: 54, height: 76),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(book.author,
                        style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 8),
                    _StatusChip(book: book),
                    if (book.status == BookStatus.borrowed)
                      Text(
                          book.returnDate == null
                              ? 'Brak terminu zwrotu'
                              : 'Termin zwrotu: ${formatReturnDate(book.returnDate!)}',
                          style: Theme.of(context).textTheme.bodySmall),
                  ])),
              const Icon(Icons.chevron_right),
            ]),
          ),
        ),
      );
}

class _BookCover extends StatelessWidget {
  const _BookCover(
      {required this.book, required this.width, required this.height});
  final Book book;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => BookCover(
      reference: book.coverUrl,
      title: book.title,
      width: width,
      height: height);
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    final label = switch (book.status) {
      BookStatus.available => 'Dostępna',
      BookStatus.borrowed =>
        'Wypożyczona${book.borrowedBy == null ? '' : ' · ${book.borrowedBy}'}',
      BookStatus.given => 'Oddana na stałe',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(99)),
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Text(label, style: Theme.of(context).textTheme.labelSmall)),
    );
  }
}

class AddBookScreen extends StatefulWidget {
  const AddBookScreen(
      {required this.repository,
      this.book,
      this.coverPicker,
      this.initialCover,
      this.isbnService,
      super.key});
  final OpenLibraryService? isbnService;
  final CoverPicker? coverPicker;
  final String? initialCover;
  final LibraryRepository repository;
  final Book? book;

  @override
  State<AddBookScreen> createState() => _AddBookScreenState();
}

class _AddBookScreenState extends State<AddBookScreen> {
  final formKey = GlobalKey<FormState>();
  final title = TextEditingController();
  final author = TextEditingController();
  final isbn = TextEditingController();
  bool lookingUp = false;
  bool searching = false;
  String? lookupMessage;
  bool lookupFailed = false;
  late final isbnService = widget.isbnService ?? OpenLibraryService();
  String condition = 'Dobry';
  late String genre = widget.book?.genre ?? defaultGenre;
  String? coverUrl;
  bool saving = false;
  bool selectingCover = false;
  late final CoverPicker coverPicker = widget.coverPicker ?? CoverPicker();

  bool get editing => widget.book != null;

  @override
  void initState() {
    super.initState();
    final book = widget.book;
    if (book != null) {
      title.text = book.title;
      author.text = book.author;
      isbn.text = book.barcode ?? '';
      condition = book.condition;
      coverUrl = book.coverUrl;
    }
    coverUrl = widget.initialCover ?? coverUrl;
  }

  Future<void> selectCover({ImageSource? source}) async {
    if (saving || selectingCover) return;
    setState(() => selectingCover = true);
    try {
      final result = source != null
          ? await coverPicker.pick(source)
          : await coverPicker.adjust(
              (await widget.repository.coverStorage.resolve(coverUrl!)).path);
      if (mounted && result != null) setState(() => coverUrl = result);
      await coverPicker.releaseExcept(mounted ? coverUrl : null);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Nie udało się otworzyć zdjęcia. Sprawdź dostęp do aparatu w ustawieniach lub wybierz zdjęcie z urządzenia.')));
      }
    } finally {
      if (mounted) {
        setState(() => selectingCover = false);
      } else {
        await coverPicker.releaseExcept();
      }
    }
  }

  Future<void> lookupIsbn() async {
    if (lookingUp || saving || selectingCover) return;
    final normalized = normalizeIsbn(isbn.text);
    if (normalized == null) {
      setState(() => lookupMessage = 'Wpisz poprawny ISBN-10 lub ISBN-13.');
      return;
    }
    setState(() {
      lookingUp = true;
      lookupMessage = null;
      lookupFailed = false;
    });
    try {
      final book = await isbnService.lookupByIsbn(normalized);
      if (!mounted || saving || normalizeIsbn(isbn.text) != normalized) return;
      if (book == null) {
        setState(() {
          lookupMessage = openLibraryNoMatchMessage;
          lookupFailed = true;
        });
        return;
      }
      // Check current values after the await, including edits made while loading.
      if (title.text.trim().isEmpty) title.text = book.title;
      if (author.text.trim().isEmpty) author.text = book.author;
      setState(() {
        coverUrl ??= book.coverUrl;
        lookupMessage =
            'Uzupełniono puste pola z Open Library. Wpisane dane zachowano.';
      });
    } catch (exception) {
      if (mounted && !saving && normalizeIsbn(isbn.text) == normalized) {
        setState(() {
          lookupMessage = openLibraryErrorMessage(exception);
          lookupFailed = true;
        });
      }
    } finally {
      if (mounted) setState(() => lookingUp = false);
    }
  }

  Future<void> searchBooks() async {
    if (saving || selectingCover || lookingUp || searching) return;
    setState(() => searching = true);
    try {
      final selected = await Navigator.push<OpenLibrarySearchResult>(
        context,
        MaterialPageRoute(
            builder: (_) => SearchBooksScreen(
                  service: isbnService,
                  initialTitle: title.text,
                  initialAuthor: author.text,
                )),
      );
      if (selected == null || !mounted) return;
      final conflicts = <String>[
        if (title.text.trim().isNotEmpty && title.text != selected.title)
          'tytuł',
        if (author.text.trim().isNotEmpty &&
            selected.author.isNotEmpty &&
            author.text != selected.author)
          'autor',
        if (isbn.text.trim().isNotEmpty &&
            selected.isbn != null &&
            normalizeIsbn(isbn.text) != selected.isbn)
          'ISBN',
        if (coverUrl != null &&
            selected.coverUrl != null &&
            coverUrl != selected.coverUrl)
          'okładka (w tym wybrane zdjęcie)',
      ];
      var replace = false;
      if (conflicts.isNotEmpty) {
        final answer = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Zastąpić wpisane dane?'),
            content:
                Text('Wybrana książka zmieni pola: ${conflicts.join(', ')}.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Anuluj')),
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Uzupełnij tylko puste pola')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Zastąp wpisane dane')),
            ],
          ),
        );
        if (answer == null || !mounted) return;
        replace = answer;
      }
      if (replace || title.text.trim().isEmpty) title.text = selected.title;
      if (selected.author.isNotEmpty &&
          (replace || author.text.trim().isEmpty)) {
        author.text = selected.author;
      }
      if (selected.isbn != null && (replace || isbn.text.trim().isEmpty)) {
        isbn.text = selected.isbn!;
      }
      setState(() {
        if (selected.coverUrl != null && (replace || coverUrl == null)) {
          coverUrl = selected.coverUrl;
        }
        lookupMessage = null;
      });
      unawaited(coverPicker.releaseExcept(coverUrl));
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  Future<void> scanBook() async {
    final scanned = await Navigator.push<ScannedBook>(
      context,
      MaterialPageRoute(
          builder: (_) => ScanBookScreen(isbnService: isbnService)),
    );
    if (scanned == null || !mounted) return;
    final book = scanned.book;
    isbn.text = scanned.isbn;
    if (book == null) {
      setState(() => lookupMessage = null);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Zeskanowano ISBN. Uzupełnij dane książki lub wyszukaj je online.')));
      return;
    }
    if (title.text.trim().isEmpty) title.text = book.title;
    if (author.text.trim().isEmpty) author.text = book.author;
    setState(() {
      coverUrl ??= book.coverUrl;
      lookupMessage = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text(
              'Uzupełniono puste pola z Open Library. Wpisane dane zachowano.')),
    );
  }

  @override
  void dispose() {
    title.dispose();
    author.dispose();
    isbn.dispose();
    if (!saving && !selectingCover) {
      unawaited(coverPicker.releaseExcept());
    }
    super.dispose();
  }

  Future<void> save() async {
    if (saving || selectingCover || !formKey.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      if (editing) {
        final updated = await widget.repository.updateBook(
          id: widget.book!.id,
          title: title.text,
          author: author.text,
          barcode: isbn.text,
          condition: condition,
          genre: genre,
          coverUrl: coverUrl,
          updateCover: true,
        );
        if (mounted) Navigator.pop(context, updated);
        return;
      }
      await widget.repository.addBook(
        title: title.text,
        author: author.text,
        coverUrl: coverUrl,
        barcode: isbn.text,
        condition: condition,
        genre: genre,
      );
      if (mounted) Navigator.pop(context, true);
    } on GenreException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on DuplicateIsbnException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(DuplicateIsbnException.message)),
      );
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint(
            'Unexpected book ${editing ? 'edit' : 'save'} failure: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content:
                  Text('Nie udało się zapisać książki. Spróbuj ponownie.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      } else {
        await coverPicker.releaseExcept();
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar:
            AppBar(title: Text(editing ? 'Edytuj książkę' : 'Dodaj książkę')),
        body: ListView(padding: routeListPadding(context), children: [
          if (!editing) ...[
            FilledButton.icon(
              onPressed: saving || selectingCover || lookingUp || searching
                  ? null
                  : searchBooks,
              icon: const Icon(Icons.manage_search),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Text('Szukaj książki po tytule lub autorze'),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed:
                  saving || selectingCover || lookingUp ? null : scanBook,
              icon: const Icon(Icons.qr_code_scanner),
              label: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('Skanuj kod kreskowy lub QR')),
            ),
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 22),
                child: Row(children: [
                  Expanded(child: Divider()),
                  Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text('lub wpisz ręcznie')),
                  Expanded(child: Divider())
                ])),
          ],
          Form(
            key: formKey,
            child: Column(children: [
              BookCover(
                  reference: coverUrl,
                  title: 'Okładka',
                  width: 100,
                  height: 144,
                  storage: widget.repository.coverStorage),
              Text(coverUrl == null ? 'Dodaj okładkę' : 'Zmień okładkę'),
              Wrap(alignment: WrapAlignment.center, children: [
                TextButton.icon(
                    onPressed: saving || selectingCover
                        ? null
                        : () => selectCover(source: ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Wybierz zdjęcie z urządzenia')),
                TextButton.icon(
                    onPressed: saving || selectingCover
                        ? null
                        : () => selectCover(source: ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Zrób zdjęcie')),
                if (!kIsWeb &&
                    coverUrl != null &&
                    !CoverStorage.isNetwork(coverUrl!))
                  TextButton(
                      onPressed:
                          saving || selectingCover ? null : () => selectCover(),
                      child: const Text('Przytnij i dopasuj')),
                if (coverUrl != null)
                  TextButton(
                      onPressed: saving || selectingCover
                          ? null
                          : () {
                              setState(() => coverUrl = null);
                              unawaited(coverPicker.releaseExcept());
                            },
                      child: const Text('Usuń okładkę')),
              ]),
              if (selectingCover) const LinearProgressIndicator(),
              const SizedBox(height: 18),
              TextFormField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'Tytuł'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Wpisz tytuł'
                      : null),
              const SizedBox(height: 14),
              TextFormField(
                  controller: author,
                  decoration: const InputDecoration(labelText: 'Autor'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Wpisz autora'
                      : null),
              const SizedBox(height: 14),
              TextFormField(
                  controller: isbn,
                  keyboardType: TextInputType.text,
                  onChanged: (_) => setState(() => lookupMessage = null),
                  decoration: const InputDecoration(
                      labelText: 'ISBN lub kod kreskowy (opcjonalnie)')),
              TextButton.icon(
                onPressed:
                    lookingUp || saving || selectingCover ? null : lookupIsbn,
                icon: const Icon(Icons.search),
                label: const Text('Pobierz dane książki'),
              ),
              if (lookingUp) ...[
                const LinearProgressIndicator(),
                const Text('Pobieranie danych…'),
              ],
              if (lookupMessage != null) ...[
                Text(lookupMessage!, semanticsLabel: lookupMessage),
                if (lookupFailed)
                  TextButton(
                    onPressed: saving || selectingCover ? null : lookupIsbn,
                    child: const Text('Spróbuj ponownie'),
                  ),
              ],
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                  initialValue: condition,
                  decoration: const InputDecoration(labelText: 'Stan'),
                  items: const ['Nowa', 'Dobry', 'Zużyta']
                      .map((value) =>
                          DropdownMenuItem(value: value, child: Text(value)))
                      .toList(),
                  onChanged: (value) => setState(() => condition = value!)),
              GenreSelector(
                  repository: widget.repository,
                  value: genre,
                  enabled: !saving && !selectingCover,
                  onChanged: (value) =>
                      setState(() => genre = value ?? defaultGenre)),
              const SizedBox(height: 22),
              SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                      onPressed: saving || selectingCover ? null : save,
                      child: Padding(
                          padding: const EdgeInsets.all(15),
                          child: Text(saving
                              ? 'Zapisywanie…'
                              : editing
                                  ? 'Zapisz zmiany'
                                  : 'Zapisz książkę')))),
            ]),
          ),
        ]),
      );
}

class BookDetailsScreen extends StatefulWidget {
  const BookDetailsScreen(
      {required this.book, required this.repository, super.key});
  final Book book;
  final LibraryRepository repository;

  @override
  State<BookDetailsScreen> createState() => _BookDetailsScreenState();
}

class _BookDetailsScreenState extends State<BookDetailsScreen> {
  late Book book = widget.book;
  int historyRevision = 0;

  @override
  void didUpdateWidget(covariant BookDetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.book.id != widget.book.id ||
        oldWidget.repository != widget.repository) {
      book = widget.book;
    }
  }

  Future<void> edit() async {
    final updated = await Navigator.push<Book>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AddBookScreen(repository: widget.repository, book: book),
      ),
    );
    if (updated != null && mounted) {
      setState(() => book = updated);
    } else if (mounted) {
      // Registry edits commit independently of the book form.
      try {
        final saved = (await widget.repository.books())
            .where((b) => b.id == book.id)
            .firstOrNull;
        if (saved != null && mounted) setState(() => book = saved);
      } catch (_) {
        // Keep the current details if reloading is temporarily unavailable.
      }
    }
  }

  Future<void> lend() async {
    final request = await showModalBottomSheet<_LoanRequest>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => const LendSheet());
    if (request == null || !mounted) return;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                scrollable: true,
                insetPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                title: Text(request.permanent
                    ? 'Potwierdź oddanie'
                    : 'Potwierdź wypożyczenie'),
                content: Text(
                    '${book.title}\n${book.author}\nOsoba: ${request.borrower}\n'
                    'Termin zwrotu: ${loanDate(request.returnDate)}'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Anuluj')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(request.permanent
                          ? 'Potwierdź oddanie'
                          : 'Potwierdź wypożyczenie')),
                ]));
    if (confirmed != true) return;
    try {
      if (request.permanent) {
        await widget.repository.giveBook(book, request.borrower);
        book = book.copyWith(
            status: BookStatus.given, borrowedBy: request.borrower);
      } else {
        final repository = widget.repository;
        final preferred = await repository.preferredOwnerName();
        if (!mounted) return;
        if (preferred == null) {
          final name = await showOwnerNameDialog(context, requiredName: true);
          if (name == null || !mounted) return;
          await repository.savePreferredOwnerName(name);
          if (!mounted) return;
        }
        await repository.lendBook(book, request.borrower, request.returnDate);
        book = book.copyWith(
            status: BookStatus.borrowed,
            borrowedBy: request.borrower,
            borrowedDate: DateTime.now(),
            returnDate: request.returnDate);
      }
      final saved =
          (await widget.repository.books()).firstWhere((b) => b.id == book.id);
      if (mounted) setState(() => book = saved);
      if (!request.permanent && mounted) await showQr();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Nie udało się wykonać operacji. Odśwież dane i spróbuj ponownie.')));
      }
    }
  }

  Future<void> showMessages() async {
    try {
      final loan = await widget.repository.loanInvitation(book.id);
      if (!mounted) return;
      await Navigator.push<void>(
          context,
          MaterialPageRoute(
              builder: (_) => LoanMessagingScreen(
                  repository: widget.repository, loan: loan, ownerSide: true)));
      final updated =
          (await widget.repository.books()).where((b) => b.id == book.id);
      if (mounted && updated.isNotEmpty) setState(() => book = updated.single);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Nie udało się otworzyć wiadomości.')));
      }
    }
  }

  Future<void> showQr() async {
    try {
      final loan = await widget.repository.loanInvitation(book.id);
      if (!mounted) return;
      await Navigator.push<void>(
          context,
          MaterialPageRoute(
              builder: (_) => LoanQrScreen(
                  loan: loan,
                  borrower: book.borrowedBy,
                  repository: widget.repository)));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Nie udało się utworzyć kodu wypożyczenia.')));
      }
    }
  }

  Future<void> returnBook() async {
    await widget.repository.returnBook(book);
    if (!mounted) return;
    setState(() {
      book = book.copyWith(status: BookStatus.available, clearLoan: true);
      historyRevision++;
    });
  }

  Future<void> deleteBook() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Usunąć książkę?'),
        content: Text(
          'Książka „${book.title}” oraz jej historia zostaną trwale usunięte.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Usuń'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.repository.deleteBook(book.id);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Szczegóły książki'),
          actions: [
            IconButton(
                onPressed: edit,
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'Edytuj książkę'),
          ],
        ),
        body: ListView(padding: routeListPadding(context), children: [
          Center(child: _BookCover(book: book, width: 118, height: 168)),
          const SizedBox(height: 18),
          Text(book.title,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w600)),
          Text(book.author,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 12),
          Center(child: _StatusChip(book: book)),
          const SizedBox(height: 22),
          Row(children: [
            Expanded(child: _Detail(label: 'Stan', value: book.condition)),
            const SizedBox(width: 10),
            Expanded(child: _Detail(label: 'Gatunek', value: book.genre))
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _Detail(label: 'ISBN', value: book.barcode ?? '—')),
            const SizedBox(width: 10),
            Expanded(
                child: _Detail(label: 'Dodano', value: _date(book.createdAt)))
          ]),
          if (book.description.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(book.description)
          ],
          const SizedBox(height: 24),
          if (book.status == BookStatus.borrowed) ...[
            OutlinedButton(
                onPressed: showMessages,
                child: const Text('Wyślij informacje SMS')),
            OutlinedButton.icon(
                onPressed: showQr,
                icon: const Icon(Icons.qr_code),
                label: const Text('Pokaż kod QR')),
            ReturnDateSection(
              book: book,
              repository: widget.repository,
              onBookChanged: (updated) => setState(() {
                book = updated;
                historyRevision++;
              }),
            ),
            const SizedBox(height: 20),
          ],
          if (book.status == BookStatus.borrowed &&
              widget.repository.reminders != null) ...[
            const SizedBox(height: 20),
            ReturnReminderSettings(
              key: ValueKey(
                  'reminder-${book.id}:${book.updatedAt.toIso8601String()}'),
              book: book,
              repository: widget.repository,
            ),
          ],
          if (book.status == BookStatus.available)
            FilledButton(
                onPressed: lend,
                child: const Padding(
                    padding: EdgeInsets.all(15),
                    child: Text('Wypożycz książkę')))
          else if (book.status == BookStatus.borrowed)
            FilledButton(
                onPressed: returnBook,
                child: const Padding(
                    padding: EdgeInsets.all(15),
                    child: Text('Oznacz jako zwróconą'))),
          const SizedBox(height: 20),
          BookHistorySection(
            key: const ValueKey('book-history'),
            repository: widget.repository,
            bookId: book.id,
            revision: (book.updatedAt, historyRevision),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: deleteBook,
            icon: const Icon(Icons.delete_outline),
            label: const Padding(
              padding: EdgeInsets.all(15),
              child: Text('Usuń książkę'),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
          ),
        ]),
      );
}

class _Detail extends StatelessWidget {
  const _Detail({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600))
          ])));
}

class LendSheet extends StatefulWidget {
  const LendSheet({super.key});
  @override
  State<LendSheet> createState() => _LendSheetState();
}

class _LendSheetState extends State<LendSheet> {
  final borrower = TextEditingController();
  bool permanent = false;
  bool dateReviewed = false;
  DateTime? returnDate;

  @override
  void dispose() {
    borrower.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Wypożycz książkę',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 18),
                  TextField(
                      controller: borrower,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                          labelText: 'Imię osoby wypożyczającej')),
                  const SizedBox(height: 12),
                  SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Oddaj na stałe'),
                      value: permanent,
                      onChanged: (value) => setState(() => permanent = value)),
                  if (!permanent)
                    ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Termin zwrotu'),
                        subtitle: Text(returnDate == null
                            ? 'Brak terminu zwrotu — wybierz datę lub pozostaw bez terminu'
                            : _date(returnDate!)),
                        trailing: const Icon(Icons.calendar_today),
                        onTap: () async {
                          final value = await showDatePicker(
                              context: context,
                              firstDate: DateTime.now(),
                              lastDate: DateTime.now()
                                  .add(const Duration(days: 3650)));
                          if (value != null && mounted) {
                            setState(() {
                              returnDate = value;
                              dateReviewed = true;
                            });
                          }
                        }),
                  if (!permanent)
                    CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Bez terminu zwrotu'),
                        value: dateReviewed && returnDate == null,
                        onChanged: (value) => setState(() {
                              dateReviewed = value ?? false;
                              returnDate = null;
                            })),
                  const SizedBox(height: 14),
                  SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                          onPressed: borrower.text.trim().isEmpty ||
                                  (!permanent && !dateReviewed)
                              ? null
                              : () => Navigator.pop(
                                  context,
                                  _LoanRequest(borrower.text.trim(), returnDate,
                                      permanent)),
                          child: const Padding(
                              padding: EdgeInsets.all(15),
                              child: Text('Dalej — sprawdź dane')))),
                ]),
          ),
        ),
      );
}

class _LoanRequest {
  const _LoanRequest(this.borrower, this.returnDate, this.permanent);
  final String borrower;
  final DateTime? returnDate;
  final bool permanent;
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    required this.repository,
    this.active = true,
    this.refreshRevision = 0,
    super.key,
  });

  final LibraryRepository repository;
  final bool active;
  final int refreshRevision;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late var history = loadHistory();
  String query = '';

  Future<({List<HistoryEntry> entries, Map<String, String> authors})>
      loadHistory() async {
    final repository = widget.repository;
    final entries = await repository.history();
    const noAuthors = <String, String>{};
    if (entries.isEmpty) return (entries: entries, authors: noAuthors);
    try {
      final books = await repository.books();
      return (
        entries: entries,
        authors: {
          for (final book in books) book.id: normalizeMainSearch(book.author)
        },
      );
    } catch (_) {
      // Titles are stored in history and remain searchable independently.
      return (entries: entries, authors: noAuthors);
    }
  }

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repository != oldWidget.repository ||
        (widget.active && !oldWidget.active) ||
        widget.refreshRevision != oldWidget.refreshRevision) {
      history = loadHistory();
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: mainScreenPadding,
        children: [
          MainScreenHeader(
            title: 'Historia',
            onSearchChanged: (value) =>
                setState(() => query = normalizeMainSearch(value)),
          ),
          FutureBuilder(
            future: history,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Nie udało się odczytać historii.');
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final (:entries, :authors) = snapshot.data!;
              if (entries.isEmpty) {
                return const _EmptyState(message: 'Brak historii wypożyczeń.');
              }
              final matches = entries.where((item) =>
                  normalizeMainSearch(item.bookTitle).contains(query) ||
                  (authors[item.bookId]?.contains(query) ?? false));
              if (matches.isEmpty) {
                return const _EmptyState(
                    message: 'Brak wpisów pasujących do wyszukiwania.');
              }
              return Column(
                children: [
                  for (final item in matches)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      leading:
                          CircleAvatar(child: Icon(_historyIcon(item.action))),
                      title: Text(item.bookTitle),
                      subtitle: Text(item.detail ?? item.action),
                      trailing: Text(_date(item.timestamp),
                          style: Theme.of(context).textTheme.bodySmall),
                    ),
                ],
              );
            },
          ),
        ],
      );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState(
      {this.message = 'Brak książek pasujących do wyszukiwania.'});
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 52),
      child: Column(children: [
        Icon(Icons.auto_stories_outlined,
            size: 48, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center)
      ]));
}

String _date(DateTime date) => formatReturnDate(date);

IconData _historyIcon(String action) => switch (action) {
      'added' => Icons.bookmark_add_outlined,
      'borrowed' => Icons.handshake_outlined,
      'returned' => Icons.keyboard_return,
      'given' => Icons.card_giftcard,
      'return_date_changed' => Icons.edit_calendar_outlined,
      'loan_extended' => Icons.more_time,
      _ => Icons.history,
    };
