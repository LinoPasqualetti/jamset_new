// LIB/SCREENS/PDF_VIEWER_ANDROID_SCREEN.DART - COMMENTATO TEMPORANEAMENTE

/*
import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';

class PdfViewerAndroidScreen extends StatefulWidget {
  final String pdfPath;

  const PdfViewerAndroidScreen({super.key, required this.pdfPath});

  @override
  _PdfViewerAndroidScreenState createState() => _PdfViewerAndroidScreenState();
}

class _PdfViewerAndroidScreenState extends State<PdfViewerAndroidScreen> {
  late PDFViewController _pdfViewController;
  int currentPage = 0;
  int totalPages = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Visualizzatore PDF'),
      ),
      body: PDFView(
        filePath: widget.pdfPath,
        autoSpacing: true,
        enableSwipe: true,
        pageSnap: true,
        swipeHorizontal: true,
        onRender: (total) {
          setState(() {
            totalPages = total ?? 0;
          });
        },
        onViewCreated: (PDFViewController pdfViewController) {
          _pdfViewController = pdfViewController;
        },
        onPageChanged: (int? page, int? total) {
          setState(() {
            currentPage = page ?? 0;
          });
        },
      ),
      bottomNavigationBar: BottomAppBar(
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Pagina ${currentPage + 1} di $totalPages'),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    onPressed: currentPage > 0
                        ? () => _pdfViewController.setPage(currentPage - 1)
                        : null,
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    onPressed: currentPage < totalPages - 1
                        ? () => _pdfViewController.setPage(currentPage + 1)
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
*/

