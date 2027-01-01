import 'dart:async';
import 'dart:io';

import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/tools/result_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:database/utils/safe_links.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Shows a page of the internet, and saves it as a PDF.
class WebToPdfPage extends StatefulWidget {
  const WebToPdfPage({super.key});

  @override
  State<WebToPdfPage> createState() => _WebToPdfPageState();
}

class _WebToPdfPageState extends State<WebToPdfPage> {
  final _address = TextEditingController();
  MethodChannel? _page;
  Uri? _opened;
  String? _title;
  int _progress = 0;
  String? _error;

  @override
  void dispose() {
    _page?.setMethodCallHandler(null);
    _address.dispose();
    super.dispose();
  }

  Future<void> _open(String text) async {
    if (text.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    final input = webAddress(text);
    if (input == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid website without login details.'),
        ),
      );
      return;
    }
    final safe = await confirmSecureLink(context, input);
    if (!mounted || safe == null) return;
    setState(() {
      _opened = safe;
      _error = null;
      _progress = 0;
    });
    unawaited(_page?.invokeMethod<void>('load', '$_opened'));
  }

  void _onCreated(int id) {
    final page = MethodChannel('app.database.vault/web_page/$id');
    page.setMethodCallHandler((call) async {
      if (!mounted) return;
      setState(() {
        switch (call.method) {
          case 'progress':
            _progress = call.arguments as int;
          case 'title':
            _title = call.arguments as String?;
          case 'address':
            _address.text = call.arguments as String;
            _error = null;
          case 'failed':
            _error = call.arguments as String?;
        }
      });
    });
    _page = page;
    unawaited(page.invokeMethod<void>('load', '$_opened'));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final isLoading = _opened != null && _error == null && _progress < 100;
    return PopScope(
      canPop: _opened == null,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final wentBack = await _page?.invokeMethod<bool>('back') ?? false;
        if (!wentBack && context.mounted) {
          _page?.setMethodCallHandler(null);
          _page = null;
          setState(() => _opened = null);
        }
      },
      child: Scaffold(
        backgroundColor: colors.backgroundBase,
        appBar: PlainBarComponent(
          title: 'Web to PDF',
          onBack: () => Navigator.of(context).pop(),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: TextInputComponent(
                controller: _address,
                hintText: 'Address or search',
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.go,
                autocorrect: false,
                autofocus: true,
                isClearable: true,
                onSubmit: _open,
              ),
            ),
            SizedBox(
              height: 2.5,
              child: isLoading
                  ? LinearProgressIndicator(
                      value: _progress / 100,
                      color: colors.primary,
                      backgroundColor: colors.fillDark,
                    )
                  : null,
            ),
            Expanded(
              child: _opened == null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(40),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SymbolComponent(
                              icon: HugeIcons.strokeRoundedBrowser,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Open a page and save it as a PDF, just as it looks. The page stays '
                              'in this app. Searches go to DuckDuckGo.',
                              textAlign: TextAlign.center,
                              style: TextStyles.body.copyWith(
                                color: colors.textLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Stack(
                      children: [
                        AndroidView(
                          viewType: 'app.database.vault/web_page',
                          onPlatformViewCreated: _onCreated,
                        ),
                        if (_error case final error?)
                          Positioned.fill(
                            child: ColoredBox(
                              color: colors.backgroundBase,
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(40),
                                  child: Text(
                                    _reason(error),
                                    textAlign: TextAlign.center,
                                    style: TextStyles.body.copyWith(
                                      color: colors.textLight,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          )
                        else
                          Positioned(
                            left: 10,
                            right: 10,
                            bottom:
                                10 + MediaQuery.viewPaddingOf(context).bottom,
                            child: GlassSurface(
                              kind: GlassKind.panel,
                              borderRadius: BorderRadius.circular(34),
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: ButtonComponent(
                                  label: 'Save as PDF',
                                  isDisabled: _progress < 70,
                                  shouldSurfaceExecutionStates: false,
                                  onTap: _save,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  static String _reason(String error) => error.startsWith('net::')
      ? switch (error) {
          'net::ERR_CLEARTEXT_NOT_PERMITTED' =>
            'This website is not safe: it only works without a private connection.',
          'net::ERR_INTERNET_DISCONNECTED' => 'You are offline.',
          _ =>
            'This page could not be opened. Check the address and your connection.',
        }
      : 'This page could not be opened. $error';

  Future<void> _save() async {
    final title = (_title ?? '').trim();
    final name =
        '${title.isEmpty || title.contains('://') ? _opened!.host : title}.pdf';
    final target = File(newPdfPath('page.pdf'));
    await target.parent.create(recursive: true);
    if (!mounted) return;
    final done = await runJob(context, 'Working…', (_) async {
      try {
        await _page!.invokeMethod<Object?>('save', {
          'out': target.path,
          'paper': [a4.width, a4.height],
          'margins': const [28.0, 28.0, 28.0, 28.0],
        });
      } on PlatformException catch (e) {
        if (e.code == 'SILENT') throw const PdfBrowserSilent();
        rethrow;
      }
      return true;
    });
    if (done == null || !mounted) return;
    await showResults(context, [ToolResult(target, name)], closesPage: true);
  }
}
