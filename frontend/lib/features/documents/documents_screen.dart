import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/api_constants.dart';
import '../../data/models/core_models.dart';
import '../../data/repositories/app_providers.dart';

class DocumentsScreen extends ConsumerStatefulWidget {
  const DocumentsScreen({super.key});

  @override
  ConsumerState<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends ConsumerState<DocumentsScreen> {
  final _searchCtrl = TextEditingController();
  int? _selectedTopicId;
  bool _uploading = false;
  bool _searching = false;
  String? _feedback;
  Map<String, dynamic>? _searchResult;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadPdf() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;

    final file = picked.files.first;
    final Uint8List? bytes = file.bytes;
    if (bytes == null) {
      setState(() => _feedback = 'Could not read selected file bytes.');
      return;
    }

    setState(() {
      _uploading = true;
      _feedback = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      await api.uploadBytes(
        '${ApiConstants.documents}/upload',
        fieldName: 'file',
        filename: file.name,
        bytes: bytes,
        fields: {
          if (_selectedTopicId != null) 'topic_id': _selectedTopicId.toString(),
        },
      );
      ref.invalidate(documentsProvider);
      ref.invalidate(dashboardProvider);
      setState(() => _feedback = 'Uploaded and indexed "${file.name}" successfully.');
    } catch (e) {
      setState(() => _feedback = 'Upload failed: $e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _deleteDoc(int id) async {
    try {
      await ref.read(apiClientProvider).delete('${ApiConstants.documents}/$id');
      ref.invalidate(documentsProvider);
      ref.invalidate(dashboardProvider);
    } catch (e) {
      setState(() => _feedback = 'Delete failed: $e');
    }
  }

  Future<void> _runSearch() async {
    final q = _searchCtrl.text.trim();
    if (q.length < 2) return;
    setState(() {
      _searching = true;
      _feedback = null;
    });
    try {
      final data = await ref.read(apiClientProvider).post(
        '${ApiConstants.documents}/search',
        body: {
          'query': q,
          if (_selectedTopicId != null) 'topic_id': _selectedTopicId,
          'top_k': 4,
        },
      );
      setState(() => _searchResult = data as Map<String, dynamic>);
    } catch (e) {
      setState(() => _feedback = 'Search failed: $e');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final docsAsync = ref.watch(documentsProvider);
    final subjectsAsync = ref.watch(subjectsProvider);
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Study Materials & RAG Knowledge Base',
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Upload PDF notes or textbook chapters. The AI Teacher retrieves relevant passages and cites the exact document.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),

        // Upload card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                subjectsAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (subjects) => _TopicDropdown(
                    subjects: subjects,
                    selectedTopicId: _selectedTopicId,
                    onChanged: (v) => setState(() => _selectedTopicId = v),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _uploading ? null : _pickAndUploadPdf,
                  icon: _uploading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.upload_file),
                  label: Text(_uploading ? 'Indexing PDF...' : 'Upload PDF Study Material'),
                ),
              ],
            ),
          ),
        ),

        if (_feedback != null) ...[
          const SizedBox(height: 10),
          Card(
            color: theme.colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_feedback!),
            ),
          ),
        ],

        const SizedBox(height: 18),
        Text(
          'Uploaded Documents',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        docsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('Failed to load documents: $e'),
          data: (docs) {
            if (docs.isEmpty) {
              return const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('No PDF materials uploaded yet. Upload a PDF above to enable document-grounded answers.'),
                ),
              );
            }
            return Column(
              children: docs
                  .map(
                    (d) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.picture_as_pdf_outlined),
                        title: Text(d.originalFilename),
                        subtitle: Text(
                          '${d.pageCount} page(s) • ${d.chunkCount} indexed chunk(s) • ${(d.fileSizeBytes / 1024).toStringAsFixed(1)} KB',
                        ),
                        trailing: IconButton(
                          tooltip: 'Delete document',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _deleteDoc(d.id),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            );
          },
        ),

        const SizedBox(height: 20),
        Text(
          'Test Semantic Retrieval (RAG)',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                decoration: const InputDecoration(
                  hintText: 'Ask or search a concept in your uploaded PDFs...',
                ),
                onSubmitted: (_) => _runSearch(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _searching ? null : _runSearch,
              icon: const Icon(Icons.search),
              label: const Text('Search'),
            ),
          ],
        ),
        if (_searchResult != null) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _searchResult!['message'].toString(),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  for (final r in (_searchResult!['results'] as List<dynamic>))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${r['document_name']} (p.${r['page_number']}) • score ${r['score']}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(r['content'].toString()),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TopicDropdown extends ConsumerWidget {
  final List<SubjectModel> subjects;
  final int? selectedTopicId;
  final ValueChanged<int?> onChanged;

  const _TopicDropdown({
    required this.subjects,
    required this.selectedTopicId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = <DropdownMenuItem<int?>>[
      const DropdownMenuItem<int?>(value: null, child: Text('All Topics (General)')),
    ];
    for (final s in subjects) {
      final topics = ref.watch(subjectTopicsProvider(s.id)).value ?? [];
      for (final t in topics) {
        items.add(
          DropdownMenuItem<int?>(
            value: t.id,
            child: Text('${s.name}: ${t.name}'),
          ),
        );
      }
    }
    return SizedBox(
      width: 280,
      child: DropdownButtonFormField<int?>(
        initialValue: items.any((i) => i.value == selectedTopicId) ? selectedTopicId : null,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Link to Topic (Optional)'),
        items: items,
        onChanged: onChanged,
      ),
    );
  }
}
