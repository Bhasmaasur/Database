import 'dart:isolate';
import 'package:dbui_components/dbui_components.dart';
import 'package:flutter/services.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/services/workbench/passage_index.dart';
import 'package:database/services/workbench/review.dart';
import 'package:database/ui/tools/read_pdf.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

Future<(List<Difference>, bool)> _align(List<String> a, List<String> b) async {
  TransferableTypedData? bytes;
  try {
    bytes = TransferableTypedData.fromList([
      await rootBundle.load('assets/models/potion.bin'),
    ]);
  } on Object {
    /* word overlap remains available */
  }
  final data = bytes;
  return Isolate.run(() {
    Potion? model;
    try {
      if (data != null) model = Potion(data.materialize().asByteData());
    } on Object {
      model = null;
    }
    return (differences(a, b, model), model != null);
  });
}

Future<void> compareText(
  BuildContext context,
  OpenPdf first,
  OpenPdf second,
) async {
  final result = await runJob(context, 'Matching pages…', (progress) async {
    final total = first.pages.length + second.pages.length + 1;
    final a = await readPdf(
      first,
      (i, n) => progress(i, total),
      allowEmpty: true,
    );
    final b = await readPdf(
      second,
      (i, n) => progress(i + first.pages.length, total),
      allowEmpty: true,
    );
    final (items, model) = await _align(a.text, b.text);
    progress(total, total);
    return (items, model, a.skipped + b.skipped);
  });
  if (!context.mounted || result == null) return;
  final (items, model, skipped) = result;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (ctx) {
        final colors = ctx.componentColors;
        Widget section(String label, String text, Color tint) => Container(
          padding: const EdgeInsets.all(13),
          width: double.infinity,
          decoration: BoxDecoration(
            color: tint.withValues(alpha: .09),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyles.mini.copyWith(color: colors.textLight),
              ),
              const SizedBox(height: 5),
              SelectableText(
                text.isEmpty ? 'No readable text' : text,
                style: TextStyles.body.copyWith(color: colors.textBase),
              ),
            ],
          ),
        );
        return Scaffold(
          appBar: const PlainBarComponent(title: 'Text changes'),
          body: SafeArea(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
              itemCount: items.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 16),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        items.isEmpty
                            ? 'No text differences found'
                            : '${items.length} ${items.length == 1 ? "entry" : "entries"} to review',
                        style: TextStyles.h2.copyWith(color: colors.textBase),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${model ? "On-device AI" : "Word matching"} · Excerpts start near the first difference on each page. Check photos and layout side by side. OCR and page matches can be inaccurate.${skipped > 0 ? " OCR was inconclusive on $skipped pages." : ""}',
                        style: TextStyles.mini.copyWith(
                          color: colors.textLight,
                        ),
                      ),
                    ],
                  );
                }
                final item = items[index - 1];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.uncertain
                          ? 'Check manually'
                          : item.before == null
                          ? 'Added page'
                          : item.after == null
                          ? 'Removed page'
                          : 'Changed text',
                      style: TextStyles.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.textBase,
                      ),
                    ),
                    if (item.before != null) ...[
                      const SizedBox(height: 8),
                      section(
                        'First PDF · Page ${item.before}',
                        item.left,
                        colors.warning,
                      ),
                    ],
                    if (item.after != null) ...[
                      const SizedBox(height: 6),
                      section(
                        'Second PDF · Page ${item.after}',
                        item.right,
                        colors.green,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        );
      },
    ),
  );
}
