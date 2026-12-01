import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/book.dart';
import '../models/genre.dart';
import '../models/loan_transfer.dart';
import '../models/owner_name.dart';
import '../models/readable_loan.dart';
import '../models/loan_message.dart';
import '../models/isbn.dart';
import '../models/return_date.dart';
import 'library_database.dart';
import '../services/cover_storage.dart';
import '../services/return_reminders.dart';

class DuplicateIsbnException implements Exception {
  const DuplicateIsbnException();

  static const message = 'Książka z tym numerem ISBN już istnieje.';

  @override
  String toString() => message;
}

class LibraryRepository {
  LibraryRepository(
      {LibraryDatabase? database,
      CoverStorage? coverStorage,
      this.reminders,
      DateTime Function()? clock})
      : _now = clock ?? DateTime.now,
        _database = database ?? LibraryDatabase.instance,
        coverStorage = coverStorage ?? CoverStorage();

  final CoverStorage coverStorage;
  final ReturnReminders? reminders;
  final DateTime Function() _now;

  DateTime get currentTime => _now();

  final LibraryDatabase _database;
  final _uuid = const Uuid();
  // Emitted only after a successful registry transaction.
  final genreChanges = ValueNotifier<GenreChange?>(null);

  Future<List<Genre>> genres() async {
    final db = await _database.database;
    final rows = await db.rawQuery(
        'SELECT g.id, g.name, COUNT(b.id) AS count FROM genres g LEFT JOIN books b ON b.genre = g.name GROUP BY g.id ORDER BY g.normalized_name');
    final count = Sqflite.firstIntValue(await db.rawQuery(
            'SELECT COUNT(*) FROM books WHERE genre = ?', [defaultGenre])) ??
        0;
    return [
      Genre('', defaultGenre, count),
      ...rows.map((r) =>
          Genre(r['id']! as String, r['name']! as String, r['count']! as int))
    ];
  }

  Future<String> _requireGenre(DatabaseExecutor txn, String name) async {
    if (name == defaultGenre) return name;
    final rows =
        await txn.query('genres', where: 'name = ?', whereArgs: [name]);
    if (rows.isEmpty) {
      throw const GenreException(
          'Wybrany gatunek już nie istnieje. Wybierz gatunek ponownie.');
    }
    return rows.single['name']! as String;
  }

  Future<Genre> saveGenre(String input, {String? id}) =>
      _database.write(() async {
        if (id == '') {
          throw const GenreException(
              'Nie można zmienić gatunku „Bez gatunku”.');
        }
        final name = validateGenreName(input);
        final key = normalizedGenre(name);
        final db = await _database.database;
        final genreId = id ?? _uuid.v4();
        String? previousName;
        try {
          await db.transaction((txn) async {
            final duplicates = await txn.query('genres',
                where: 'normalized_name = ? AND id != ?',
                whereArgs: [key, genreId]);
            if (duplicates.isNotEmpty) {
              throw const GenreException('Ten gatunek już istnieje.');
            }
            if (id == null) {
              await txn.insert('genres',
                  {'id': genreId, 'name': name, 'normalized_name': key});
            } else {
              final old =
                  await txn.query('genres', where: 'id = ?', whereArgs: [id]);
              if (old.isEmpty) {
                throw const GenreException('Wybrany gatunek już nie istnieje.');
              }
              previousName = old.single['name']! as String;
              await txn.update('genres', {'name': name, 'normalized_name': key},
                  where: 'id = ?', whereArgs: [id]);
              await txn.update('books', {'genre': name},
                  where: 'genre = ?', whereArgs: [old.single['name']]);
            }
          });
        } on DatabaseException catch (e) {
          if (e.isUniqueConstraintError()) {
            throw const GenreException('Ten gatunek już istnieje.');
          }
          throw const GenreException('Nie udało się zapisać gatunku.');
        }
        genreChanges.value = GenreChange(previousName, name);
        return Genre(genreId, name, 0);
      });

  Future<void> deleteGenre(String id) => _database.write(() async {
        if (id.isEmpty) {
          throw const GenreException(
              'Nie można zmienić gatunku „Bez gatunku”.');
        }
        final db = await _database.database;
        late String previousName;
        await db.transaction((txn) async {
          final rows =
              await txn.query('genres', where: 'id = ?', whereArgs: [id]);
          if (rows.isEmpty) {
            throw const GenreException('Wybrany gatunek już nie istnieje.');
          }
          previousName = rows.single['name']! as String;
          await txn.update('books', {'genre': defaultGenre},
              where: 'genre = ?', whereArgs: [rows.single['name']]);
          await txn.delete('genres', where: 'id = ?', whereArgs: [id]);
        });
        genreChanges.value = GenreChange(previousName, null);
      });

  Future<String?> preferredOwnerName() async {
    final db = await _database.database;
    return _preferredOwnerName(db);
  }

  Future<String?> _preferredOwnerName(DatabaseExecutor db) async {
    final rows = await db.query('local_preferences',
        where: 'key = ?', whereArgs: ['qr_owner_name']);
    return rows.isEmpty ? null : rows.single['value']! as String;
  }

  Future<void> savePreferredOwnerName(String input) =>
      _database.write(() async {
        final name = validateOwnerName(input);
        final db = await _database.database;
        if (name == null) {
          await db.delete('local_preferences',
              where: 'key = ?', whereArgs: ['qr_owner_name']);
        } else {
          await db.insert(
              'local_preferences', {'key': 'qr_owner_name', 'value': name},
              conflictAlgorithm: ConflictAlgorithm.replace);
        }
      });

  Future<LoanTransfer> loanInvitation(String bookId) =>
      _database.write(() async {
        final db = await _database.database;
        return db.transaction((txn) => _loanInvitation(txn, bookId));
      });

  Future<LoanTransfer> _loanInvitation(DatabaseExecutor txn, String bookId,
      {bool dateOnly = false}) async {
    final rows = await txn.query('books', where: 'id = ?', whereArgs: [bookId]);
    if (rows.isEmpty) throw StateError('Nie znaleziono książki.');
    final book = Book.fromMap(rows.single);
    if (book.status != BookStatus.borrowed || book.borrowedDate == null) {
      throw StateError('Brak aktywnego wypożyczenia.');
    }
    final instances = await txn.query('owner_loan_instances',
        where: 'book_id = ?', whereArgs: [bookId]);
    // Existing v3 active loans receive a durable ID without rewriting books/history.
    final loanId =
        instances.isEmpty ? _uuid.v4() : instances.single['loan_id']! as String;
    if (instances.isEmpty) {
      await txn.insert(
          'owner_loan_instances', {'book_id': bookId, 'loan_id': loanId});
    }
    final saved = await txn
        .query('loan_transfers', where: 'loan_id = ?', whereArgs: [loanId]);
    final old = saved.isEmpty
        ? null
        : LoanTransfer.decode(saved.single['payload']! as String);
    final owner = dateOnly ? old?.owner : await _preferredOwnerName(txn);
    final isbn = normalizeIsbn(book.barcode);
    if (old != null &&
        (dateOnly ||
            (old.title == book.title &&
                old.author == book.author &&
                old.isbn == isbn &&
                old.owner == owner)) &&
        old.returnDate == book.returnDate) {
      return old;
    }
    final invitation = LoanTransfer(
        transferId: old?.transferId ?? _uuid.v4(),
        loanId: loanId,
        bookId: book.id,
        title: dateOnly && old != null ? old.title : book.title,
        author: dateOnly && old != null ? old.author : book.author,
        isbn: dateOnly && old != null ? old.isbn : isbn,
        owner: owner,
        borrowedAt: old?.borrowedAt ?? book.borrowedDate!,
        returnDate: book.returnDate,
        issuedAt: _now(),
        revision: (old?.revision ?? 0) + 1);
    final payload = invitation.encode();
    LoanTransfer.decode(payload);
    await txn.insert('loan_transfers', {'loan_id': loanId, 'payload': payload},
        conflictAlgorithm: ConflictAlgorithm.replace);
    return invitation;
  }

  Future<List<LoanTransfer>> borrowedLoans() async {
    final db = await _database.database;
    final rows = await db.rawQuery(
        'SELECT b.*, o.due AS local_due FROM borrowed_loans b LEFT JOIN borrowed_due_overrides o ON o.loan_id = b.loan_id ORDER BY b.rowid DESC');
    final local =
        await db.query('local_borrowed_entries', orderBy: 'rowid DESC');
    return [
      ...rows.map((r) {
        final loan = LoanTransfer.decode(r['payload']! as String);
        return LoanTransfer(
            protocolSource: loan,
            transferId: loan.transferId,
            loanId: loan.loanId,
            bookId: loan.bookId,
            title: loan.title,
            author: loan.author,
            owner: loan.owner,
            isbn: loan.isbn,
            borrowedAt: loan.borrowedAt,
            issuedAt: loan.issuedAt,
            revision: loan.revision,
            returnDate: r['local_due'] == null
                ? loan.returnDate
                : DateTime.parse(r['local_due']! as String));
      }),
      ...local.map((r) => LoanTransfer(
          origin: r['origin']! as String,
          transferId: '',
          bookId: '',
          loanId: r['id']! as String,
          title: r['title']! as String,
          author: r['author']! as String,
          owner: r['owner']! as String,
          isbn: r['isbn'] as String?,
          borrowedAt: DateTime.parse(r['borrowed']! as String),
          issuedAt: DateTime.parse(r['borrowed']! as String),
          revision: 0,
          returnDate:
              r['due'] == null ? null : DateTime.parse(r['due']! as String))),
    ];
  }

  Future<String> saveLocalBorrowed(ReadableLoan input,
          {required String origin, String? smsSource}) =>
      _database.write(() async {
        if (!['sms', 'manual'].contains(origin) ||
            (origin == 'sms') != (smsSource != null)) {
          throw const FormatException('Nieprawidłowe źródło wpisu.');
        }
        final loan = input.validated();
        final source =
            smsSource == null ? null : ReadableLoan.canonicalSms(smsSource);
        String? alternateSource;
        if (source != null) {
          ReadableLoan.parse(source, today: _now());
          final newline = source.indexOf('\n');
          final alternateHeader = source.startsWith(ReadableLoan.header)
              ? ReadableLoan.legacyHeader
              : ReadableLoan.header;
          alternateSource = '$alternateHeader${source.substring(newline)}';
        }
        final db = await _database.database;
        return db.transaction((txn) async {
          if (source != null &&
              (await txn.query('local_borrowed_entries',
                      where: 'sms_source IN (?, ?)',
                      whereArgs: [source, alternateSource],
                      limit: 1))
                  .isNotEmpty) {
            throw const FormatException('Ta wiadomość SMS została już dodana.');
          }
          // Local UUIDs are never owner-issued protocol identities.
          final id = 'local-${_uuid.v4()}';
          await txn.insert('local_borrowed_entries', {
            'id': id,
            'origin': origin,
            'title': loan.title,
            'author': loan.author,
            'owner': loan.owner,
            'isbn': loan.isbn,
            'borrowed': loan.borrowedAt.toIso8601String(),
            'due': loan.returnDate?.toIso8601String(),
            'sms_source': source,
          });
          return id;
        });
      });

  Future<void> changeBorrowedDueDate(LoanTransfer loan, DateTime date) =>
      _database.write(() async {
        final checked = ReadableLoan(
                title: loan.title,
                author: loan.author,
                owner: loan.owner ?? 'Nie podano',
                borrowedAt: loan.borrowedAt,
                returnDate: date,
                isbn: loan.isbn)
            .validated();
        final db = await _database.database;
        final qr = loan.origin == 'qr';
        await db.transaction((txn) async {
          if (qr) {
            final rows = await txn.query('borrowed_loans',
                where: 'loan_id = ?', whereArgs: [loan.loanId]);
            if (rows.isEmpty) {
              throw const FormatException(
                  'Nie znaleziono lokalnego wypożyczenia.');
            }
            await txn.insert(
                'borrowed_due_overrides',
                {
                  'loan_id': loan.loanId,
                  'due': checked.returnDate!.toIso8601String()
                },
                conflictAlgorithm: ConflictAlgorithm.replace);
          } else {
            final count = await txn.update('local_borrowed_entries',
                {'due': checked.returnDate!.toIso8601String()},
                where: 'id = ? AND origin = ?',
                whereArgs: [loan.loanId, loan.origin]);
            if (count != 1) {
              throw const FormatException(
                  'Nie znaleziono lokalnego wypożyczenia.');
            }
          }
        });
      });

  Future<void> importLoan(LoanTransfer invitation) => _database.write(() async {
        final payload = invitation.encode();
        final incoming = LoanTransfer.decode(payload);
        final db = await _database.database;
        await db.transaction((txn) async {
          final rows = await txn.query('borrowed_loans',
              where: 'loan_id = ?', whereArgs: [incoming.loanId]);
          if (rows.isNotEmpty) {
            final old = LoanTransfer.decode(rows.single['payload']! as String);
            if (payload == old.encode()) return;
            if (incoming.transferId != old.transferId ||
                incoming.bookId != old.bookId ||
                incoming.borrowedAt != old.borrowedAt ||
                incoming.revision <= old.revision ||
                incoming.issuedAt.isBefore(old.issuedAt)) {
              throw const FormatException(
                  'Kod jest starszy lub koliduje z zapisanym wypożyczeniem.');
            }
            await txn.update('borrowed_loans',
                {'payload': payload, 'revision': incoming.revision},
                where: 'loan_id = ?', whereArgs: [incoming.loanId]);
          } else {
            await txn.insert('borrowed_loans', {
              'loan_id': incoming.loanId,
              'transfer_id': incoming.transferId,
              'payload': payload,
              'revision': incoming.revision
            });
          }
        });
      });

  Future<void> deleteBorrowedLoan(String loanId, {String origin = 'qr'}) =>
      _database.write(() async {
        final db = await _database.database;
        await db.transaction((txn) async {
          if (origin == 'qr') {
            await txn.delete('borrowed_loans',
                where: 'loan_id = ?', whereArgs: [loanId]);
            await _deleteLoanPersonalData(txn, 'borrower', loanId);
          } else {
            await txn.delete('local_borrowed_entries',
                where: 'id = ? AND origin = ?', whereArgs: [loanId, origin]);
            await _deleteLoanPersonalData(txn, 'borrower_$origin', loanId);
          }
        });
      });

  Future<void> _checkRequest(
      DatabaseExecutor txn, LoanMessage input, Book book) async {
    final request = LoanMessage.decode(input.encode());
    if (request.type != 'extension_request' ||
        request.bookId != book.id ||
        book.status != BookStatus.borrowed) {
      throw const FormatException('Prośba nie dotyczy aktywnego wypożyczenia.');
    }
    final instances = await txn.query('owner_loan_instances',
        where: 'book_id = ? AND loan_id = ?',
        whereArgs: [book.id, request.loanId]);
    final transfers = await txn.query('loan_transfers',
        where: 'loan_id = ?', whereArgs: [request.loanId]);
    final decisions = await txn.query('loan_messages',
        where: 'role = ? AND request_id = ?',
        whereArgs: ['owner', request.requestId]);
    if (decisions.isNotEmpty) {
      throw const FormatException(
          'Ta prośba ma już zapisaną decyzję. Otwórz ją w historii wiadomości.');
    }
    if (instances.isEmpty ||
        transfers.isEmpty ||
        !request.matches(
            LoanTransfer.decode(transfers.single['payload']! as String)) ||
        (book.returnDate == null ? null : calendarDate(book.returnDate!)) !=
            request.previousDate) {
      throw const FormatException(
          'Prośba dotyczy starszego terminu lub innego wypożyczenia.');
    }
    final validation =
        loanExtensionValidation(book.returnDate, request.newDate, _now());
    if (validation != null) throw FormatException(validation);
  }

  /// Read-only preview. Approval repeats these checks under SQLite's write lock.
  Future<Book> previewExtension(LoanMessage request) async {
    final db = await _database.database;
    return db.transaction((txn) async {
      final rows = await txn
          .query('books', where: 'id = ?', whereArgs: [request.bookId]);
      if (rows.isEmpty) throw const FormatException('Nie znaleziono książki.');
      final book = Book.fromMap(rows.single);
      await _checkRequest(txn, request, book);
      return book;
    });
  }

  Future<LoanMessage> decideExtension(LoanMessage request, bool approved) =>
      _database.write(() async {
        if (approved) {
          await _updateReturnDate(request.bookId, request.newDate,
              extension: true, request: request);
        } else {
          final db = await _database.database;
          await db.transaction((txn) async {
            final rows = await txn
                .query('books', where: 'id = ?', whereArgs: [request.bookId]);
            if (rows.isEmpty) {
              throw const FormatException('Nie znaleziono książki.');
            }
            await _checkRequest(txn, request, Book.fromMap(rows.single));
            final decision = request.decision(false, _now(), request.revision);
            await txn.insert('loan_messages', {
              'role': 'owner',
              'request_id': request.requestId,
              'loan_id': request.loanId,
              'request': request.encode(),
              'decision': decision.encode(),
              'state': 'rejected',
            });
          });
        }
        final rows = await messages('owner', loanId: request.loanId);
        return LoanMessage.decode(rows.singleWhere(
                (r) => r['request_id'] == request.requestId)['decision']!
            as String);
      });

  Future<LoanMessage> prepareExtension(String loanId, DateTime date) =>
      _database.write(() async {
        final db = await _database.database;
        return db.transaction((txn) async {
          final rows = await txn.query('borrowed_loans',
              where: 'loan_id = ?', whereArgs: [loanId]);
          if (rows.isEmpty || rows.single['local_status'] != 'active') {
            throw const FormatException(
                'Brak aktywnego lokalnego wypożyczenia.');
          }
          final loan = LoanTransfer.decode(rows.single['payload']! as String);
          final validation =
              loanExtensionValidation(loan.returnDate, date, _now());
          if (validation != null) throw FormatException(validation);
          final request = LoanMessage(
              type: 'extension_request',
              requestId: _uuid.v4(),
              loanId: loan.loanId,
              bookId: loan.bookId,
              previousDate: loan.returnDate == null
                  ? null
                  : calendarDate(loan.returnDate!),
              newDate: calendarDate(date),
              revision: loan.revision,
              timestamp: _now());
          final code = request.encode();
          LoanMessage.decode(code);
          await txn.insert('loan_messages', {
            'role': 'borrower',
            'request_id': request.requestId,
            'loan_id': loanId,
            'request': code,
            'state': 'prepared'
          });
          return request;
        });
      });

  Future<List<Map<String, Object?>>> messages(String role,
      {String? loanId}) async {
    final db = await _database.database;
    return db.query('loan_messages',
        where: loanId == null ? 'role = ?' : 'role = ? AND loan_id = ?',
        whereArgs: loanId == null ? [role] : [role, loanId],
        orderBy: 'rowid DESC');
  }

  Future<void> markRequestSent(String requestId) => _database.write(() async {
        final db = await _database.database;
        await db.update('loan_messages', {'state': 'pending'},
            where:
                "role = 'borrower' AND request_id = ? AND state = 'prepared'",
            whereArgs: [requestId]);
      });

  Future<LoanTransfer> _checkConfirmation(
      DatabaseExecutor txn, LoanMessage input) async {
    final message = LoanMessage.decode(input.encode());
    if (message.type != 'extension_approved') {
      throw const FormatException('Wklej kod zatwierdzonego przedłużenia.');
    }
    final rows = await txn.query('borrowed_loans',
        where: 'loan_id = ?', whereArgs: [message.loanId]);
    if (rows.isEmpty || rows.single['local_status'] != 'active') {
      throw const FormatException(
          'Nie znaleziono aktywnego wypożyczenia na tym urządzeniu.');
    }
    final loan = LoanTransfer.decode(rows.single['payload']! as String);
    final prior = await txn.query('loan_messages',
        where: "role = 'borrower' AND request_id = ?",
        whereArgs: [message.requestId]);
    if (prior.isNotEmpty && prior.single['state'] == 'imported') {
      if (prior.single['decision'] == message.encode()) return loan;
      throw const FormatException(
          'Konflikt kodów o tym samym identyfikatorze.');
    }
    if (!message.matches(loan) || message.timestamp.isBefore(loan.issuedAt)) {
      throw const FormatException(
          'Potwierdzenie dotyczy innego wypożyczenia lub starszego terminu.');
    }
    if (prior.isNotEmpty) {
      final request = LoanMessage.decode(prior.single['request']! as String);
      if (request.loanId != message.loanId ||
          request.bookId != message.bookId ||
          request.previousDate != message.previousDate ||
          request.newDate != message.newDate ||
          request.revision != message.revision) {
        throw const FormatException(
            'Potwierdzenie nie odpowiada zapisanej prośbie.');
      }
    }
    return loan;
  }

  Future<LoanTransfer> previewConfirmation(LoanMessage message) async {
    final db = await _database.database;
    return db.transaction((txn) => _checkConfirmation(txn, message));
  }

  Future<void> importConfirmation(LoanMessage message) =>
      _database.write(() async {
        final db = await _database.database;
        await db.transaction((txn) async {
          final loan = await _checkConfirmation(txn, message);
          final prior = await txn.query('loan_messages',
              where: "role = 'borrower' AND request_id = ?",
              whereArgs: [message.requestId]);
          if (prior.isNotEmpty && prior.single['state'] == 'imported') return;
          final updated = LoanTransfer(
              transferId: loan.transferId,
              loanId: loan.loanId,
              bookId: loan.bookId,
              title: loan.title,
              author: loan.author,
              isbn: loan.isbn,
              owner: loan.owner,
              borrowedAt: loan.borrowedAt,
              issuedAt: message.timestamp,
              returnDate: message.newDate,
              revision: message.newRevision!);
          final code = updated.encode();
          LoanTransfer.decode(code);
          await txn.update(
              'borrowed_loans', {'payload': code, 'revision': updated.revision},
              where: 'loan_id = ?', whereArgs: [loan.loanId]);
          if (prior.isEmpty) {
            await txn.insert('loan_messages', {
              'role': 'borrower',
              'request_id': message.requestId,
              'loan_id': message.loanId,
              'request': message.encode(),
              'decision': message.encode(),
              'state': 'imported'
            });
          } else {
            await txn.update('loan_messages',
                {'decision': message.encode(), 'state': 'imported'},
                where: "role = 'borrower' AND request_id = ?",
                whereArgs: [message.requestId]);
          }
        });
      });

  Future<String?> contact(String role, String loanId) async {
    final db = await _database.database;
    final rows = await db.query('loan_contacts',
        where: 'role = ? AND loan_id = ?', whereArgs: [role, loanId]);
    return rows.isEmpty ? null : rows.single['phone'] as String;
  }

  Future<void> saveContact(String role, String loanId, String phone) =>
      _database.write(() async {
        if (!RegExp(r'^[+0-9 ()-]{0,40}$').hasMatch(phone)) {
          throw const FormatException('Nieprawidłowy numer telefonu.');
        }
        final db = await _database.database;
        if (phone.trim().isEmpty) {
          await db.delete('loan_contacts',
              where: 'role = ? AND loan_id = ?', whereArgs: [role, loanId]);
        } else {
          await db.insert('loan_contacts',
              {'role': role, 'loan_id': loanId, 'phone': phone.trim()},
              conflictAlgorithm: ConflictAlgorithm.replace);
        }
      });

  Future<List<Book>> books() async {
    final db = await _database.database;
    final rows = await db.query('books', orderBy: 'created_at DESC');
    return rows.map(Book.fromMap).toList();
  }

  Future<List<HistoryEntry>> history() async {
    final db = await _database.database;
    final rows = await db.query('history', orderBy: 'timestamp DESC');
    return rows.map(HistoryEntry.fromMap).toList();
  }

  Future<List<HistoryEntry>> historyForBook(
    String bookId, {
    required int limit,
    String? beforeId,
  }) async {
    final db = await _database.database;
    // Read the cursor's stored timestamp verbatim, including legacy formats.
    const cursorTimestamp = '(SELECT timestamp FROM history WHERE id = ?)';
    final rows = await db.query(
      'history',
      where: beforeId == null
          ? 'book_id = ?'
          : 'book_id = ? AND timestamp <= $cursorTimestamp '
              'AND (timestamp < $cursorTimestamp OR id < ?)',
      whereArgs: [
        bookId,
        if (beforeId != null) ...[beforeId, beforeId, beforeId],
      ],
      orderBy: 'timestamp DESC, id DESC',
      limit: limit,
    );
    return rows.map(HistoryEntry.fromMap).toList();
  }

  Future<void> _assertUniqueBarcode(DatabaseExecutor db, String? barcode,
      {String? exceptId}) async {
    if (barcode == null) return;
    final identity = bookBarcodeIdentity(barcode);
    final rows = await db.query('books',
        columns: ['barcode'],
        where: exceptId == null
            ? 'barcode IS NOT NULL'
            : 'id != ? AND barcode IS NOT NULL',
        whereArgs: exceptId == null ? null : [exceptId]);
    if (rows.any(
        (row) => bookBarcodeIdentity(row['barcode'] as String?) == identity)) {
      throw const DuplicateIsbnException();
    }
  }

  Future<Book> addBook({
    required String title,
    required String author,
    String description = '',
    String? coverUrl,
    String? barcode,
    String condition = 'Dobry',
    String genre = defaultGenre,
  }) =>
      _database.write(() async {
        final normalizedBarcode = normalizeBookBarcode(barcode);
        final db = await _database.database;
        await _assertUniqueBarcode(db, normalizedBarcode);
        final nativeCover =
            kIsWeb ? null : await coverStorage.persist(coverUrl);
        final now = _now();
        late final Book book;
        try {
          await db.transaction((txn) async {
            // Recheck under SQLite's write lock, including equivalent 10/13 values
            // that the unchanged text-only unique index cannot compare.
            await _assertUniqueBarcode(txn, normalizedBarcode);
            await _requireGenre(txn, genre);
            final savedCover = kIsWeb
                ? await coverStorage.persistBrowserCover(coverUrl, txn)
                : nativeCover;
            book = Book(
              id: _uuid.v4(),
              title: title.trim(),
              author: author.trim(),
              description: description.trim(),
              coverUrl: savedCover,
              barcode: normalizedBarcode,
              condition: condition,
              genre: genre,
              createdAt: now,
              updatedAt: now,
            );
            try {
              await txn.insert('books', book.toMap());
            } on DatabaseException catch (error) {
              // The preflight check cannot prevent concurrent inserts. Translate only
              // the barcode unique constraint, leaving all other DB failures intact.
              if (normalizedBarcode != null &&
                  error.isUniqueConstraintError('books.barcode')) {
                throw const DuplicateIsbnException();
              }
              rethrow;
            }
            await txn.insert(
                'history', _event(book, 'added', 'Dodano na półkę').toMap());
          });
        } catch (_) {
          if (nativeCover != coverUrl) await _deleteUnusedCover(nativeCover);
          rethrow;
        }
        return book;
      });

  /// Updates metadata only; loan state and linked history remain untouched.
  /// Additional metadata fields can be added here without changing loan writes.
  Future<Book> updateBook({
    required String id,
    required String title,
    required String author,
    String? barcode,
    required String condition,
    String? coverUrl,
    bool updateCover = false,
    String? genre,
  }) =>
      _database.write(() async {
        if (title.trim().isEmpty || author.trim().isEmpty) {
          throw ArgumentError('Title and author are required');
        }
        final normalizedBarcode = normalizeBookBarcode(barcode);
        final db = await _database.database;
        var storedCover = updateCover && !kIsWeb
            ? await coverStorage.persist(coverUrl)
            : null;
        String? previousCover;
        late final Book result;
        try {
          result = await db.transaction((txn) async {
            final rows =
                await txn.query('books', where: 'id = ?', whereArgs: [id]);
            if (rows.isEmpty) throw StateError('Book no longer exists');
            final current = rows.single;
            previousCover = current['cover_url'] as String?;
            await _assertUniqueBarcode(txn, normalizedBarcode, exceptId: id);
            if (kIsWeb && updateCover) {
              storedCover =
                  await coverStorage.persistBrowserCover(coverUrl, txn);
            }
            final changes = <String, Object?>{
              'title': title.trim(),
              'author': author.trim(),
              'barcode': normalizedBarcode,
              'condition': condition,
              if (genre != null) 'genre': await _requireGenre(txn, genre),
              if (updateCover) 'cover_url': storedCover,
            };
            if (changes.entries
                .every((entry) => current[entry.key] == entry.value)) {
              return Book.fromMap(current);
            }
            changes['updated_at'] = _now().toIso8601String();
            try {
              await txn
                  .update('books', changes, where: 'id = ?', whereArgs: [id]);
            } on DatabaseException catch (error) {
              if (normalizedBarcode != null &&
                  error.isUniqueConstraintError('books.barcode')) {
                throw const DuplicateIsbnException();
              }
              rethrow;
            }
            return Book.fromMap({...current, ...changes});
          });
        } catch (_) {
          // Only rollback-created files are candidates here; never existing covers.
          if (!kIsWeb && storedCover != coverUrl) {
            await _deleteUnusedCover(storedCover);
          }
          rethrow;
        }
        // The write has committed. Cleanup cannot change the saved result.
        if (updateCover && previousCover != storedCover) {
          await _deleteUnusedCover(previousCover);
        }
        return result;
      });

  Future<void> _refreshReminders() async {
    try {
      await reminders?.reconcile();
    } catch (error) {
      // Loan writes are committed; retry OS synchronization on next app resume.
      if (kDebugMode) debugPrint('Reminder synchronization failed: $error');
    }
  }

  Future<Book> updateReturnDate(String bookId, DateTime? date) =>
      _updateReturnDate(bookId, date);

  Future<Book> extendLoan(String bookId, DateTime date) =>
      _updateReturnDate(bookId, date, extension: true);

  Future<Book> approveReadableExtension(LoanTransfer loan, DateTime date) =>
      _updateReturnDate(loan.bookId, date,
          extension: true, expectedLoanId: loan.loanId);

  Future<Book> _updateReturnDate(String bookId, DateTime? date,
          {bool extension = false,
          LoanMessage? request,
          String? expectedLoanId}) =>
      _database.write(() async {
        final db = await _database.database;
        var changed = false;
        final updated = await db.transaction((txn) async {
          final rows =
              await txn.query('books', where: 'id = ?', whereArgs: [bookId]);
          if (rows.isEmpty) {
            throw const ReturnDateException('Nie znaleziono książki.');
          }
          final current = Book.fromMap(rows.single);
          if (expectedLoanId != null) {
            final instance = await txn.query('owner_loan_instances',
                where: 'book_id = ? AND loan_id = ?',
                whereArgs: [bookId, expectedLoanId]);
            if (instance.isEmpty) {
              throw const FormatException(
                  'Wypożyczenie zmieniło się. Otwórz aktualny zapis książki.');
            }
          }
          if (request != null) {
            await _checkRequest(txn, request, current);
            if (calendarDate(date!) != request.newDate) {
              throw const FormatException('Termin nie odpowiada prośbie.');
            }
          }
          if (current.status != BookStatus.borrowed) {
            throw const ReturnDateException(
                'Termin zwrotu można zmienić tylko dla wypożyczonej książki.');
          }
          final oldDate = current.returnDate == null
              ? null
              : calendarDate(current.returnDate!);
          final newDate = date == null ? null : calendarDate(date);
          final now = _now();
          if (extension) {
            final validation = loanExtensionValidation(oldDate, newDate, now);
            if (validation != null) throw ReturnDateException(validation);
          } else if (oldDate == newDate) {
            return current;
          }
          if (newDate != null && newDate.isBefore(calendarDate(now))) {
            throw const ReturnDateException(
                'Termin zwrotu nie może być w przeszłości.');
          }
          final changes = <String, Object?>{
            'return_date': newDate?.toIso8601String(),
            'updated_at': now.toIso8601String(),
          };
          await txn
              .update('books', changes, where: 'id = ?', whereArgs: [bookId]);
          await txn.insert(
              'history',
              HistoryEntry(
                id: _uuid.v4(),
                bookId: current.id,
                bookTitle: current.title,
                action: extension ? 'loan_extended' : 'return_date_changed',
                detail:
                    '${extension ? 'Przedłużono wypożyczenie' : 'Zmieniono termin zwrotu'}: ${returnDateHistoryValue(oldDate)} → ${returnDateHistoryValue(newDate)}',
                timestamp: now,
              ).toMap());
          // Only refresh an existing export. Ordinary date management must not
          // depend on whether a legacy loan can be represented by the QR protocol.
          final exported = await txn.rawQuery(
              'SELECT t.loan_id FROM loan_transfers t JOIN owner_loan_instances i ON t.loan_id = i.loan_id WHERE i.book_id = ?',
              [bookId]);
          final next = exported.isEmpty
              ? null
              : await _loanInvitation(txn, bookId, dateOnly: true);
          if (request != null) {
            final decision = request.decision(true, now, next!.revision);
            await txn.insert('loan_messages', {
              'role': 'owner',
              'request_id': request.requestId,
              'loan_id': request.loanId,
              'request': request.encode(),
              'decision': decision.encode(),
              'state': 'approved',
            });
          }
          changed = true;
          return Book.fromMap({...rows.single, ...changes});
        });
        if (changed) await _refreshReminders();
        return updated;
      });

  Future<void> lendBook(Book book, String borrower, DateTime? dueDate) =>
      _transitionLoan(book, 'borrowed', person: borrower, dueDate: dueDate);

  Future<void> giveBook(Book book, String recipient) =>
      _transitionLoan(book, 'given', person: recipient);

  Future<void> returnBook(Book book) => _transitionLoan(book, 'returned');

  Future<void> _deleteLoanPersonalData(
      DatabaseExecutor txn, String role, String loanId) async {
    for (final table in ['loan_messages', 'loan_contacts']) {
      await txn.delete(table,
          where: 'role = ? AND loan_id = ?', whereArgs: [role, loanId]);
    }
  }

  Future<Set<String>> _ownerLoanIdsForBook(
      DatabaseExecutor txn, String bookId) async {
    final active = await txn.query('owner_loan_instances',
        columns: ['loan_id'], where: 'book_id = ?', whereArgs: [bookId]);
    // New lending periods use the borrowed history event's UUID. Keep this
    // lookup before deleting books, which cascades their history/active mapping.
    final history = await txn.query('history',
        columns: ['id'],
        where: 'book_id = ? AND action = ?',
        whereArgs: [bookId, 'borrowed']);
    final ids = <String>{
      ...active.map((r) => r['loan_id']! as String),
      ...history.map((r) => r['id']! as String),
    };
    // Legacy v3 active loans were assigned an independent UUID on first export.
    // Their snapshots survive return/re-lending and retain the owning book ID.
    final transfers = await txn.query('loan_transfers');
    for (final row in transfers) {
      final loan = LoanTransfer.decode(row['payload']! as String);
      if (loan.bookId == bookId) ids.add(row['loan_id']! as String);
    }
    final messages = await txn.query('loan_messages',
        columns: ['loan_id', 'request'],
        where: 'role = ?',
        whereArgs: ['owner']);
    for (final row in messages) {
      final request = LoanMessage.decode(row['request']! as String);
      if (request.bookId == bookId) ids.add(row['loan_id']! as String);
    }
    return ids;
  }

  Future<void> deleteBook(String bookId) => _database.write(() async {
        final db = await _database.database;
        final previousCover = await db.transaction((txn) async {
          final rows = await txn.query('books',
              columns: ['cover_url'], where: 'id = ?', whereArgs: [bookId]);
          final loanIds = await _ownerLoanIdsForBook(txn, bookId);
          await txn.update('return_reminders', {'enabled': 0},
              where: 'book_id = ?', whereArgs: [bookId]);
          await txn.delete('books', where: 'id = ?', whereArgs: [bookId]);
          for (final loanId in loanIds) {
            await _deleteLoanPersonalData(txn, 'owner', loanId);
            await txn.delete('loan_transfers',
                where: 'loan_id = ?', whereArgs: [loanId]);
          }
          return rows.isEmpty ? null : rows.single['cover_url'] as String?;
        });
        await _refreshReminders();
        await _deleteUnusedCover(previousCover);
      });

  Future<void> _deleteUnusedCover(String? reference) async {
    if (reference == null || !CoverStorage.isManaged(reference)) return;
    try {
      final db = await _database.database;
      // Check and delete while holding SQLite's write lock, so another save
      // cannot start referencing this file between the check and deletion.
      await db.transaction((txn) async {
        final users = await txn.query('books',
            columns: ['id'],
            where: 'cover_url = ?',
            whereArgs: [reference],
            limit: 1);
        if (users.isEmpty) {
          if (kIsWeb) {
            await txn.delete('browser_covers',
                where: 'path = ?', whereArgs: [reference]);
          } else {
            await coverStorage.delete(reference);
          }
        }
      });
    } catch (error, stackTrace) {
      // Cleanup is best effort, including unexpected storage/DB failures.
      // Preserve the original transaction error or successful committed result.
      if (kDebugMode) {
        debugPrint('Cover cleanup failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }
  }

  Future<void> _transitionLoan(Book snapshot, String action,
          {String? person, DateTime? dueDate}) =>
      _database.write(() async {
        final name = person?.trim();
        if (action != 'returned' && (name == null || name.isEmpty)) {
          throw ArgumentError('Wpisz imię osoby.');
        }
        final db = await _database.database;
        await db.transaction((txn) async {
          final rows = await txn.query('books',
              where: 'id = ?', whereArgs: [snapshot.id], limit: 1);
          if (rows.isEmpty) throw StateError('Nie znaleziono książki.');
          final current = Book.fromMap(rows.single);
          final valid = switch (action) {
            'borrowed' => current.status == BookStatus.available,
            'returned' => current.status == BookStatus.borrowed,
            'given' => current.status != BookStatus.given,
            _ => false,
          };
          if (!valid) {
            throw StateError('Stan książki nie pozwala na tę operację.');
          }
          if (snapshot.status != current.status) {
            throw StateError('Stan książki zmienił się. Odśwież dane książki.');
          }
          if (current.status == BookStatus.borrowed &&
              action != 'borrowed' &&
              (current.status != BookStatus.borrowed ||
                  snapshot.borrowedDate != current.borrowedDate ||
                  snapshot.borrowedBy != current.borrowedBy)) {
            throw StateError(
                'Wypożyczenie zmieniło się. Odśwież dane książki.');
          }
          final now = _now();
          final changes = <String, Object?>{
            'status': switch (action) {
              'borrowed' => 'borrowed',
              'given' => 'given',
              _ => 'available',
            },
            'borrowed_by': action == 'returned' ? null : name,
            'borrowed_date': action == 'returned'
                ? null
                : action == 'given' && current.status == BookStatus.borrowed
                    ? current.borrowedDate?.toIso8601String()
                    : now.toIso8601String(),
            'return_date':
                action == 'borrowed' ? dueDate?.toIso8601String() : null,
            'updated_at': now.toIso8601String(),
          };
          // Never write metadata from a potentially stale UI snapshot.
          await txn.update('books', changes,
              where: 'id = ?', whereArgs: [current.id]);
          final detail = switch (action) {
            'borrowed' => 'Wypożyczono: $name',
            'given' => 'Oddano na stałe: $name',
            _ => 'Oznaczono jako zwróconą',
          };
          final event = _event(current, action, detail, now);
          await txn.insert('history', event.toMap());
          await txn.delete('owner_loan_instances',
              where: 'book_id = ?', whereArgs: [current.id]);
          if (action == 'borrowed') {
            await txn.insert('owner_loan_instances',
                {'book_id': current.id, 'loan_id': event.id});
          }
          await txn.update('return_reminders', {'enabled': 0},
              where: 'book_id = ?', whereArgs: [current.id]);
        });
        await _refreshReminders();
      });

  HistoryEntry _event(Book book, String action,
          [String? detail, DateTime? at]) =>
      HistoryEntry(
        id: _uuid.v4(),
        bookId: book.id,
        bookTitle: book.title,
        action: action,
        detail: detail,
        timestamp: at ?? _now(),
      );
}
