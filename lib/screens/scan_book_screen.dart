import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models/isbn.dart';
import '../services/open_library_service.dart';

class ScannedBook {
  const ScannedBook({required this.isbn, required this.book});

  final String isbn;
  final OpenLibraryBook? book;
}

class ScanBookScreen extends StatefulWidget {
  const ScanBookScreen({this.isbnService, super.key});

  final OpenLibraryService? isbnService;

  @override
  State<ScanBookScreen> createState() => _ScanBookScreenState();
}

class _ScanBookScreenState extends State<ScanBookScreen> {
  final controller = MobileScannerController(
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.qrCode,
    ],
  );
  late final service = widget.isbnService ?? OpenLibraryService();

  bool lookingUp = false;
  bool torchEnabled = false;
  String? error;
  String? scannedIsbn;
  OpenLibraryBook? result;

  @override
  void dispose() {
    unawaited(controller.dispose());
    super.dispose();
  }

  Future<void> detect(BarcodeCapture capture) async {
    if (!mounted || scannedIsbn != null) return;
    for (final barcode in capture.barcodes) {
      final isbn = normalizeIsbn(barcode.rawValue);
      if (isbn == null) continue;
      if (kIsWeb) {
        scannedIsbn = isbn;
        Navigator.pop(context, ScannedBook(isbn: isbn, book: null));
      } else {
        await lookup(isbn);
      }
      return;
    }
  }

  Future<void> lookup(String isbn) async {
    setState(() {
      lookingUp = true;
      error = null;
      scannedIsbn = isbn;
    });
    try {
      await controller.stop();
      if (!mounted) return;
      final book = await service.lookupByIsbn(isbn);
      if (!mounted) return;
      setState(() {
        result = book;
        error = book == null ? openLibraryNoMatchMessage : null;
      });
    } catch (exception) {
      if (mounted) {
        setState(() => error = openLibraryErrorMessage(exception));
      }
    } finally {
      if (mounted) setState(() => lookingUp = false);
    }
  }

  Future<void> retry() async {
    setState(() {
      result = null;
      error = null;
      scannedIsbn = null;
    });
    await controller.start();
  }

  Future<void> toggleTorch() async {
    await controller.toggleTorch();
    if (mounted) setState(() => torchEnabled = !torchEnabled);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          systemOverlayStyle: const SystemUiOverlayStyle(
            statusBarBrightness: Brightness.dark,
            statusBarIconBrightness: Brightness.light,
          ),
          title: const Text('Skanuj ISBN'),
          actions: [
            if (!kIsWeb)
              IconButton(
                onPressed: toggleTorch,
                tooltip: torchEnabled ? 'Wyłącz latarkę' : 'Włącz latarkę',
                icon: Icon(
                    torchEnabled ? Icons.flashlight_off : Icons.flashlight_on),
              ),
          ],
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            MobileScanner(controller: controller, onDetect: detect),
            const _ScannerOverlay(),
            if (lookingUp)
              const ColoredBox(
                color: Color(0x99000000),
                child: Center(
                    child: CircularProgressIndicator(color: Colors.white)),
              ),
            if (result != null)
              _ResultSheet(
                isbn: scannedIsbn!,
                book: result!,
                onRetry: retry,
                onConfirm: () => Navigator.pop(
                  context,
                  ScannedBook(isbn: scannedIsbn!, book: result!),
                ),
              ),
            if (error != null)
              _ErrorSheet(
                message: error!,
                onRetry: retry,
                onManualEntry: () => Navigator.pop(
                  context,
                  ScannedBook(isbn: scannedIsbn!, book: null),
                ),
              ),
          ],
        ),
      );
}

class _ScannerOverlay extends StatelessWidget {
  const _ScannerOverlay();

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: SafeArea(
          top: false,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Container(
                    width: 280,
                    height: 170,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 3),
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Umieść kod ISBN w ramce',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _ResultSheet extends StatelessWidget {
  const _ResultSheet({
    required this.isbn,
    required this.book,
    required this.onRetry,
    required this.onConfirm,
  });

  final String isbn;
  final OpenLibraryBook book;
  final VoidCallback onRetry;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Znaleziono książkę',
                      style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  if (book.coverUrl != null) ...[
                    Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          book.coverUrl!,
                          width: 92,
                          height: 132,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Text(book.title,
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text('${book.author} · ISBN $isbn'),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                          child: OutlinedButton(
                              onPressed: onRetry,
                              child: const Text('Skanuj ponownie'))),
                      const SizedBox(width: 10),
                      Expanded(
                          child: FilledButton(
                              onPressed: onConfirm,
                              child: const Text('Użyj danych'))),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _ErrorSheet extends StatelessWidget {
  const _ErrorSheet({
    required this.message,
    required this.onRetry,
    required this.onManualEntry,
  });
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onManualEntry;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(message, textAlign: TextAlign.center),
                  if (message != openLibraryNoMatchMessage)
                    const Text('Możesz dodać książkę ręcznie.'),
                  const SizedBox(height: 14),
                  SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                          onPressed: onManualEntry,
                          child: const Text('Wpisz dane ręcznie'))),
                  TextButton(
                    onPressed: onRetry,
                    child: const Text('Skanuj ponownie'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
