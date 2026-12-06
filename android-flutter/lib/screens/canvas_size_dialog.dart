import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/page_sizes.dart';

Future<CanvasSize?> chooseCanvasSize(
  BuildContext context, {
  String title = 'New Canvas',
}) => showDialog<CanvasSize>(
  context: context,
  builder: (_) => _CanvasSizeDialog(title: title),
);

class _CanvasSizeDialog extends StatefulWidget {
  final String title;
  const _CanvasSizeDialog({required this.title});
  @override
  State<_CanvasSizeDialog> createState() => _CanvasSizeDialogState();
}

class _CanvasSizeDialogState extends State<_CanvasSizeDialog> {
  final width = TextEditingController(text: '1600');
  final height = TextEditingController(text: '1600');
  final form = GlobalKey<FormState>();

  @override
  void dispose() {
    width.dispose();
    height.dispose();
    super.dispose();
  }

  String? validate(String? value) {
    final number = int.tryParse(value ?? '');
    return number == null || number < 64 || number > 8192
        ? 'Use 64–8192 pixels'
        : null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: const Color(0xfffff7e9),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    title: Row(
      children: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: Colors.blue),
          child: const Text('Cancel'),
        ),
        Expanded(
          child: Text(
            widget.title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18),
          ),
        ),
        IconButton(
          tooltip: 'Create Canvas',
          icon: const Icon(Icons.check, size: 17),
          color: Colors.blue,
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(
                context,
                CanvasSize(
                  'Custom',
                  int.parse(width.text),
                  int.parse(height.text),
                ),
              );
            }
          },
        ),
      ],
    ),
    content: SizedBox(
      width: 360,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final size in canvasSizes)
              ListTile(
                dense: true,
                title: Text(size.name),
                subtitle: Text('${size.width} × ${size.height} px'),
                selected:
                    width.text == '${size.width}' &&
                    height.text == '${size.height}',
                onTap:
                    () => setState(() {
                      width.text = '${size.width}';
                      height.text = '${size.height}';
                    }),
              ),
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Custom size'),
            ),
            const SizedBox(height: 8),
            Form(
              key: form,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final entry in [('Width', width), ('Height', height)])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: TextFormField(
                          controller: entry.$2,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          validator: validate,
                          decoration: InputDecoration(
                            labelText: '${entry.$1} (px)',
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
    ),
  );
}
