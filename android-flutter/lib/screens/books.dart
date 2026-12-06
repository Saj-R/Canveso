import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/artwork.dart';
import '../studio_theme.dart';
import '../services/export_service.dart';
import '../editor.dart';

const bookTitles = [
  'Watercolor Wonders',
  'Forest Friends',
  'Christmas Magic',
  'Spooky & Sweet',
  'Ocean Adventures',
  'My Little Garden',
];
const bookTemplates = [
  [0, 7],
  [1, 11],
  [2, 10],
  [3, 8],
  [5, 9],
  [7, 6],
];

class BooksLibrary extends StatefulWidget {
  final ArtworkStore store;
  final Future<bool> Function()? onUnlock;
  const BooksLibrary({super.key, required this.store, this.onUnlock});
  @override
  State<BooksLibrary> createState() => _BooksLibraryState();
}

class _BooksLibraryState extends State<BooksLibrary> {
  String filter = 'All';
  bool busy = false;
  Future<void> openTemplate(int id) async {
    if (busy) return;
    if (id >= 2 && !widget.store.books.values.any((b) => b.templateId == id)) {
      if (await widget.onUnlock?.call() != true || !mounted) return;
    }
    setState(() => busy = true);
    try {
      var b =
          widget.store.books.values
              .where((b) => b.templateId == id)
              .firstOrNull;
      if (b == null) {
        b = await widget.store.createBook(bookTitles[id]);
        b.templateId = id;
        final catalog =
            jsonDecode(
                  await rootBundle.loadString('assets/template_catalog.json'),
                )
                as List;
        for (final index in bookTemplates[id]) {
          final item = catalog.firstWhere((v) => v['id'] == index);
          final page = widget.store.openTemplate(
            index,
            item['title'] as String,
            detailed: item['detailed'] as bool,
          );
          final copy = Artwork.fromJson(
            page.toJson()
              ..['id'] = ArtworkStore.newId()
              ..['homeTemplate'] = false,
          );
          await widget.store.retain(copy);
          b.pages.add(copy.id);
        }
        await widget.store.save();
      }
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => BookEditor(store: widget.store, book: b!),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> create() async {
    final field = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder:
          (_) => AlertDialog(
            title: const Text('Create a Book'),
            content: TextField(
              controller: field,
              decoration: const InputDecoration(labelText: 'Book name'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, field.text.trim()),
                child: const Text('Create'),
              ),
            ],
          ),
    );
    if (title == null || title.isEmpty) return;
    final b = await widget.store.createBook(title);
    if (mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => BookEditor(store: widget.store, book: b),
        ),
      );
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          StudioButton(
            selected: true,
            onPressed: create,
            child: const Text('+ Create a Book'),
          ),
          const Spacer(),
        ],
      ),
      const SizedBox(height: 18),
      const Text(
        'Coloring Books',
        style: TextStyle(
          color: studioInk,
          fontSize: 28,
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 14),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final name in [
              'All',
              'Nature',
              'Animals',
              'Holidays',
              'My Books',
            ])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(name),
                  selected: filter == name,
                  onSelected: (_) => setState(() => filter = name),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Expanded(
        child:
            busy
                ? const Center(child: CircularProgressIndicator())
                : LayoutBuilder(
                  builder:
                      (context, box) => GridView.count(
                        crossAxisCount: box.maxWidth > 800 ? 3 : 2,
                        childAspectRatio: .95,
                        mainAxisSpacing: 14,
                        crossAxisSpacing: 14,
                        children: [
                          if (filter != 'My Books')
                            for (var i = 0; i < 6; i++)
                              if (filter == 'All' ||
                                  filter ==
                                      [
                                        'Nature',
                                        'Animals',
                                        'Holidays',
                                        'Holidays',
                                        'Animals',
                                        'Nature',
                                      ][i])
                                GestureDetector(
                                  onTap: () => openTemplate(i),
                                  child: StudioPanel(
                                    child: Column(
                                      children: [
                                        Text(
                                          bookTitles[i],
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: studioInk,
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const Text(
                                          '2 pages',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                        if (i >= 2 &&
                                            !widget.store.books.values.any(
                                              (b) => b.templateId == i,
                                            ))
                                          const Icon(
                                            Icons.lock_rounded,
                                            color: Colors.purple,
                                            size: 22,
                                          ),
                                        Expanded(
                                          child: Image.asset(
                                            'assets/catalog/cover_${[0, 1, 2, 3, 5, 7][i]}.png',
                                            fit: BoxFit.contain,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                          for (final b in widget.store.books.values.where(
                            (b) => b.templateId == null,
                          ))
                            GestureDetector(
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder:
                                        (_) => BookEditor(
                                          store: widget.store,
                                          book: b,
                                        ),
                                  ),
                                );
                                if (mounted) setState(() {});
                              },
                              onLongPress:
                                  () => showBookActions(
                                    context,
                                    widget.store,
                                    b,
                                    () => setState(() {}),
                                  ),
                              child: StudioPanel(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.menu_book,
                                      size: 60,
                                      color: Colors.purple,
                                    ),
                                    Text(b.title),
                                    Text('${b.pages.length} pages'),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                ),
      ),
    ],
  );
}

Future<void> showBookActions(
  BuildContext context,
  ArtworkStore store,
  ColoringBook book,
  VoidCallback refresh,
) async {
  final action = await showModalBottomSheet<String>(
    context: context,
    builder:
        (_) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final a in ['Duplicate', 'Export PDF', 'Print', 'Delete'])
                ListTile(
                  title: Text(
                    a,
                    style: TextStyle(color: a == 'Delete' ? Colors.red : null),
                  ),
                  onTap: () => Navigator.pop(context, a),
                ),
            ],
          ),
        ),
  );
  if (action == 'Duplicate') await store.duplicateBook(book);
  if (action == 'Delete') {
    if (!context.mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            title: const Text('Delete book?'),
            content: const Text('Your original artworks remain in My Art.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text(
                  'Delete',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
    );
    if (yes == true) await store.deleteBook(book.id);
  }
  if (action == 'Export PDF' || action == 'Print') {
    final pages =
        book.pages
            .map((id) => store.documents[id])
            .whereType<Artwork>()
            .toList();
    final bytes = await ExportService.pdf(
      pages,
      title: book.title,
      cover: store.documents[book.coverId],
    );
    if (action == 'Print') {
      await ExportService.printPdf(bytes, book.title);
    } else {
      await ExportService.share(bytes, name: book.title, isPdf: true);
    }
  }
  refresh();
}

class BookEditor extends StatefulWidget {
  final ArtworkStore store;
  final ColoringBook book;
  const BookEditor({super.key, required this.store, required this.book});
  @override
  State<BookEditor> createState() => _BookEditorState();
}

class _BookEditorState extends State<BookEditor> {
  Future<void> addPages() async {
    await showModalBottomSheet<void>(
      context: context,
      builder:
          (_) => SafeArea(
            child: ListView(
              children: [
                for (final a in widget.store.gallery)
                  ListTile(
                    title: Text(a.title),
                    trailing: Icon(
                      widget.book.pages.contains(a.id)
                          ? Icons.check
                          : Icons.add,
                    ),
                    onTap: () {
                      if (!widget.book.pages.contains(a.id)) {
                        widget.book.pages.add(a.id);
                      }
                      widget.store.save();
                      setState(() {});
                      Navigator.pop(context);
                    },
                  ),
              ],
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: studioBlue,
    appBar: AppBar(
      title: Text(widget.book.title),
      actions: [
        IconButton(icon: const Icon(Icons.add), onPressed: addPages),
        IconButton(
          icon: const Icon(Icons.ios_share),
          onPressed:
              () => showBookActions(
                context,
                widget.store,
                widget.book,
                () => setState(() {}),
              ),
        ),
      ],
    ),
    body: ReorderableListView(
      onReorder: (from, to) {
        setState(() {
          if (to > from) to--;
          final id = widget.book.pages.removeAt(from);
          widget.book.pages.insert(to, id);
        });
        widget.store.save();
      },
      children: [
        for (final id in widget.book.pages)
          Dismissible(
            key: ValueKey(id),
            direction: DismissDirection.endToStart,
            background: const ColoredBox(
              color: Colors.red,
              child: Icon(Icons.delete, color: Colors.white),
            ),
            onDismissed: (_) {
              setState(() => widget.book.pages.remove(id));
              widget.store.save();
            },
            child: Card(
              child: ListTile(
                title: Text(widget.store.documents[id]?.title ?? 'Page'),
                subtitle: Text(
                  widget.book.coverId == id
                      ? 'Cover'
                      : 'Page ${widget.book.pages.indexOf(id) + 1}',
                ),
                onTap: () async {
                  final art = widget.store.documents[id];
                  if (art != null) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder:
                            (_) => DrawingEditor(
                              artwork: art,
                              store: widget.store,
                            ),
                      ),
                    );
                  }
                  if (mounted) setState(() {});
                },
                trailing: IconButton(
                  icon: Icon(
                    widget.book.coverId == id ? Icons.star : Icons.star_border,
                  ),
                  tooltip: 'Use as cover',
                  onPressed: () {
                    setState(() => widget.book.coverId = id);
                    widget.store.save();
                  },
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
