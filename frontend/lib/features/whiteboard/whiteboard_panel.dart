import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/lesson_models.dart';

class WhiteboardPanel extends StatefulWidget {
  final List<AIWhiteboardCommand> aiCommands;
  final List<StudentStroke> initialStrokes;
  final ValueChanged<List<StudentStroke>>? onSave;
  final Future<List<WhiteboardSnapshotModel>> Function()? onLoadSnapshots;
  final ValueChanged<WhiteboardSnapshotModel>? onApplySnapshot;
  final ValueChanged<AIWhiteboardCommand>? onAiElementTapped;
  final Widget? stageOverlay;
  final String subtitle;

  const WhiteboardPanel({
    super.key,
    required this.aiCommands,
    required this.initialStrokes,
    this.onSave,
    this.onLoadSnapshots,
    this.onApplySnapshot,
    this.onAiElementTapped,
    this.stageOverlay,
    this.subtitle = 'Interactive Lesson Board',
  });

  @override
  State<WhiteboardPanel> createState() => _WhiteboardPanelState();
}

class _WhiteboardPanelState extends State<WhiteboardPanel>
    with SingleTickerProviderStateMixin {
  String _tool = 'pen'; // inspect | pen | eraser | line | arrow | rect | circle | text | formula
  Color _color = const Color(0xFF60A5FA);
  double _strokeWidth = 3.0;
  bool _showAiLayer = true;
  bool _darkBoard = true;
  int? _selectedAiIndex;

  late List<StudentStroke> _strokes;
  final List<StudentStroke> _redoStack = [];
  StudentStroke? _activeStroke;
  bool _saving = false;

  late final AnimationController _aiAnimCtrl;
  String _lastAiSignature = '';

  static const _palette = [
    Color(0xFF60A5FA),
    Color(0xFF34D399),
    Color(0xFFF87171),
    Color(0xFFC084FC),
    Color(0xFFFBBF24),
    Color(0xFFF8FAFC),
    Color(0xFF1E40AF),
  ];

  String _computeSignature(List<AIWhiteboardCommand> cmds) {
    return cmds.map((c) => '${c.type}:${c.text ?? ''}:${c.start?.x ?? ''}:${c.position?.x ?? ''}').join('|');
  }

  void _triggerAiWritingAnimation() {
    if (widget.aiCommands.isEmpty) {
      _aiAnimCtrl.value = 1.0;
      return;
    }
    final ms = (widget.aiCommands.length * 620).clamp(1600, 5200);
    _aiAnimCtrl.duration = Duration(milliseconds: ms);
    _aiAnimCtrl.forward(from: 0.0);
  }

  @override
  void initState() {
    super.initState();
    _strokes = List<StudentStroke>.from(widget.initialStrokes);
    _aiAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _lastAiSignature = _computeSignature(widget.aiCommands);
    _triggerAiWritingAnimation();
  }

  @override
  void dispose() {
    _aiAnimCtrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant WhiteboardPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialStrokes != widget.initialStrokes && _activeStroke == null) {
      _strokes = List<StudentStroke>.from(widget.initialStrokes);
    }
    final sig = _computeSignature(widget.aiCommands);
    if (sig != _lastAiSignature) {
      _lastAiSignature = sig;
      _selectedAiIndex = null;
      _triggerAiWritingAnimation();
    }
  }

  NormalizedPoint _toNormalized(Offset localPos, Size size) {
    final nx = (localPos.dx / math.max(1.0, size.width)).clamp(0.0, 1.0);
    final ny = (localPos.dy / math.max(1.0, size.height)).clamp(0.0, 1.0);
    return NormalizedPoint(nx, ny);
  }

  int? _hitTestAiCommand(NormalizedPoint pt) {
    for (int i = widget.aiCommands.length - 1; i >= 0; i--) {
      final cmd = widget.aiCommands[i];
      if (cmd.type == 'node' && cmd.position != null) {
        final hw = (cmd.width ?? 0.28) / 2;
        final hh = (cmd.height ?? 0.14) / 2;
        if ((pt.x - cmd.position!.x).abs() <= hw && (pt.y - cmd.position!.y).abs() <= hh) {
          return i;
        }
      } else if ((cmd.type == 'formula' || cmd.type == 'text') && cmd.position != null) {
        if ((pt.x - cmd.position!.x).abs() <= 0.24 && (pt.y - cmd.position!.y).abs() <= 0.06) {
          return i;
        }
      } else if (cmd.type == 'rect' && cmd.start != null && cmd.width != null && cmd.height != null) {
        if (pt.x >= cmd.start!.x &&
            pt.x <= cmd.start!.x + cmd.width! &&
            pt.y >= cmd.start!.y &&
            pt.y <= cmd.start!.y + cmd.height!) {
          return i;
        }
      } else if (cmd.type == 'circle' && cmd.center != null && cmd.radius != null) {
        final dx = pt.x - cmd.center!.x;
        final dy = pt.y - cmd.center!.y;
        if (dx * dx + dy * dy <= (cmd.radius! * 1.15) * (cmd.radius! * 1.15)) {
          return i;
        }
      }
    }
    return null;
  }

  Future<void> _handleCanvasTap(Offset localPos, Size size) async {
    if (_tool == 'inspect') {
      final pt = _toNormalized(localPos, size);
      final hitIdx = _hitTestAiCommand(pt);
      setState(() => _selectedAiIndex = hitIdx);
      if (hitIdx != null) {
        widget.onAiElementTapped?.call(widget.aiCommands[hitIdx]);
      }
      return;
    }
    await _handleTapForAnnotation(localPos, size);
  }

  Future<void> _handleTapForAnnotation(Offset localPos, Size size) async {
    if (_tool != 'text' && _tool != 'formula') return;
    final isFormula = _tool == 'formula';
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isFormula ? 'Add Formula Pill' : 'Add Board Annotation'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: isFormula ? 'e.g. F = m * a  or  E = 1/2 mv^2' : 'Type annotation...',
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (text != null && text.trim().isNotEmpty) {
      setState(() {
        _redoStack.clear();
        _strokes.add(
          StudentStroke(
            tool: _tool,
            color: _color,
            strokeWidth: _strokeWidth,
            points: [_toNormalized(localPos, size)],
            text: text.trim(),
          ),
        );
      });
    }
  }

  Future<void> _openSnapshotsDialog() async {
    if (widget.onLoadSnapshots == null) return;
    final snaps = await widget.onLoadSnapshots!();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Saved Whiteboard Snapshots'),
        content: SizedBox(
          width: 420,
          height: 300,
          child: snaps.isEmpty
              ? const Center(child: Text('No saved snapshots for this lesson yet.'))
              : ListView.builder(
                  itemCount: snaps.length,
                  itemBuilder: (_, i) {
                    final s = snaps[i];
                    return ListTile(
                      leading: CircleAvatar(child: Text('${s.stepIndex + 1}')),
                      title: Text(s.title),
                      subtitle: Text(
                        '${s.aiCommands.length} AI shape(s) • ${s.studentStrokes.length} student stroke(s)',
                      ),
                      trailing: TextButton(
                        onPressed: () {
                          widget.onApplySnapshot?.call(s);
                          setState(() {
                            _redoStack.clear();
                            _strokes = List<StudentStroke>.from(s.studentStrokes);
                          });
                          Navigator.of(ctx).pop();
                        },
                        child: const Text('Load'),
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
        ],
      ),
    );
  }

  void _undo() {
    if (_strokes.isEmpty) return;
    setState(() {
      _redoStack.add(_strokes.removeLast());
    });
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    setState(() {
      _strokes.add(_redoStack.removeLast());
    });
  }

  void _clear() {
    if (_strokes.isEmpty) return;
    setState(() {
      _redoStack.clear();
      _strokes.clear();
    });
  }

  Future<void> _saveBoard() async {
    if (widget.onSave == null) return;
    setState(() => _saving = true);
    try {
      widget.onSave!(List<StudentStroke>.from(_strokes));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
              border: Border(
                bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.3)),
              ),
            ),
            child: LayoutBuilder(
              builder: (context, headerConstraints) {
                final compactHeader = headerConstraints.maxWidth < 430;
                return Row(
                  children: [
                    Icon(Icons.draw_outlined, size: 18, color: theme.colorScheme.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Digital Whiteboard',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            widget.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                    AnimatedBuilder(
                      animation: _aiAnimCtrl,
                      builder: (context, _) {
                        final writing = _showAiLayer &&
                            widget.aiCommands.isNotEmpty &&
                            _aiAnimCtrl.isAnimating;
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (writing) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  'Writing...',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Finish Writing Instantly',
                                padding: const EdgeInsets.all(4),
                                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                onPressed: () => _aiAnimCtrl.value = 1.0,
                                icon: const Icon(Icons.fast_forward, size: 18),
                              ),
                            ] else if (_showAiLayer && widget.aiCommands.isNotEmpty)
                              IconButton(
                                tooltip: 'Replay AI Board Writing',
                                padding: const EdgeInsets.all(4),
                                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                onPressed: _triggerAiWritingAnimation,
                                icon: const Icon(Icons.play_circle_outline, size: 19),
                              ),
                          ],
                        );
                      },
                    ),
                    IconButton(
                      tooltip: _darkBoard ? 'Switch to White Board' : 'Switch to Smartboard Dark',
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      onPressed: () => setState(() => _darkBoard = !_darkBoard),
                      icon: Icon(
                        _darkBoard ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                        size: 19,
                      ),
                    ),
                    if (compactHeader)
                      IconButton(
                        tooltip: _showAiLayer ? 'Hide AI Layer' : 'Show AI Layer',
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () => setState(() => _showAiLayer = !_showAiLayer),
                        icon: Icon(
                          _showAiLayer ? Icons.layers : Icons.layers_clear_outlined,
                          color: _showAiLayer ? theme.colorScheme.primary : null,
                          size: 19,
                        ),
                      )
                    else
                      FilterChip(
                        label: const Text('AI Layer'),
                        selected: _showAiLayer,
                        onSelected: (v) => setState(() => _showAiLayer = v),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (widget.onLoadSnapshots != null)
                      IconButton(
                        tooltip: 'Snapshot History',
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: _openSnapshotsDialog,
                        icon: const Icon(Icons.history, size: 19),
                      ),
                    if (widget.onSave != null)
                      IconButton(
                        tooltip: 'Save Whiteboard',
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: _saving ? null : _saveBoard,
                        icon: const Icon(Icons.save_outlined, size: 20),
                      ),
                  ],
                );
              },
            ),
          ),
          // Drawing toolbar
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                if (widget.onAiElementTapped != null)
                  _toolBtn('inspect', Icons.touch_app, 'Inspect Diagram (Click element to ask AI)'),
                _toolBtn('pen', Icons.edit, 'Pen'),
                _toolBtn('eraser', Icons.cleaning_services_outlined, 'Eraser'),
                _toolBtn('line', Icons.horizontal_rule, 'Line'),
                _toolBtn('arrow', Icons.arrow_right_alt, 'Arrow'),
                _toolBtn('rect', Icons.crop_square, 'Rectangle'),
                _toolBtn('circle', Icons.circle_outlined, 'Circle'),
                _toolBtn('text', Icons.text_fields, 'Text Annotation'),
                _toolBtn('formula', Icons.functions, 'Formula Pill'),
                const VerticalDivider(width: 14),
                for (final c in _palette)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: InkWell(
                      onTap: () => setState(() {
                        _color = c;
                        if (_tool == 'eraser') _tool = 'pen';
                      }),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _color == c ? theme.colorScheme.primary : Colors.white,
                            width: _color == c ? 2.5 : 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 85,
                  child: Slider(
                    value: _strokeWidth,
                    min: 1.5,
                    max: 12.0,
                    onChanged: (v) => setState(() => _strokeWidth = v),
                  ),
                ),
                IconButton(
                  tooltip: 'Undo',
                  onPressed: _strokes.isEmpty ? null : _undo,
                  icon: const Icon(Icons.undo, size: 19),
                ),
                IconButton(
                  tooltip: 'Redo',
                  onPressed: _redoStack.isEmpty ? null : _redo,
                  icon: const Icon(Icons.redo, size: 19),
                ),
                IconButton(
                  tooltip: 'Clear Student Strokes',
                  onPressed: _strokes.isEmpty ? null : _clear,
                  icon: const Icon(Icons.delete_sweep_outlined, size: 19),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Canvas area with desktop mouse cursor & touch/stylus support
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
                return MouseRegion(
                  cursor: _tool == 'inspect'
                      ? SystemMouseCursors.click
                      : (_tool == 'text' || _tool == 'formula')
                          ? SystemMouseCursors.text
                          : SystemMouseCursors.precise,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) => _handleCanvasTap(details.localPosition, canvasSize),
                    onPanStart: (details) {
                      if (_tool == 'text' || _tool == 'formula' || _tool == 'inspect') return;
                      final pt = _toNormalized(details.localPosition, canvasSize);
                      setState(() {
                        _redoStack.clear();
                        _activeStroke = StudentStroke(
                          tool: _tool,
                          color: _tool == 'eraser'
                              ? (_darkBoard ? const Color(0xFF0F172A) : Colors.white)
                              : _color,
                          strokeWidth: _tool == 'eraser' ? _strokeWidth * 3.0 : _strokeWidth,
                          points: [pt],
                        );
                      });
                    },
                    onPanUpdate: (details) {
                      if (_activeStroke == null) return;
                      final pt = _toNormalized(details.localPosition, canvasSize);
                      setState(() {
                        if (_activeStroke!.tool == 'pen' || _activeStroke!.tool == 'eraser') {
                          _activeStroke = StudentStroke(
                            tool: _activeStroke!.tool,
                            color: _activeStroke!.color,
                            strokeWidth: _activeStroke!.strokeWidth,
                            points: [..._activeStroke!.points, pt],
                          );
                        } else {
                          final start = _activeStroke!.points.first;
                          _activeStroke = StudentStroke(
                            tool: _activeStroke!.tool,
                            color: _activeStroke!.color,
                            strokeWidth: _activeStroke!.strokeWidth,
                            points: [start, pt],
                          );
                        }
                      });
                    },
                    onPanEnd: (_) {
                      if (_activeStroke == null) return;
                      setState(() {
                        _strokes.add(_activeStroke!);
                        _activeStroke = null;
                      });
                    },
                    child: Container(
                      color: _darkBoard ? const Color(0xFF0F172A) : Colors.white,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: AnimatedBuilder(
                              animation: _aiAnimCtrl,
                              builder: (context, _) => CustomPaint(
                                size: canvasSize,
                                painter: _WhiteboardPainter(
                                  aiCommands: _showAiLayer ? widget.aiCommands : const [],
                                  aiProgress: _aiAnimCtrl.value,
                                  selectedAiIndex: _selectedAiIndex,
                                  strokes: [
                                    ..._strokes,
                                    ?_activeStroke,
                                  ],
                                  darkBoard: _darkBoard,
                                ),
                              ),
                            ),
                          ),
                          if (widget.onAiElementTapped != null &&
                              _showAiLayer &&
                              widget.aiCommands.isNotEmpty)
                            Positioned(
                              left: 10,
                              bottom: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: (_darkBoard ? Colors.black : Colors.white)
                                      .withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.cyanAccent.withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Text(
                                  _tool == 'inspect'
                                      ? 'Click any box or formula to ask Prof. Aria!'
                                      : 'Tip: Select Inspect (👆) to click any diagram box',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: _darkBoard ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                                  ),
                                ),
                              ),
                            ),
                          if (widget.stageOverlay != null)
                            Positioned(
                              right: 12,
                              bottom: 12,
                              child: widget.stageOverlay!,
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolBtn(String toolKey, IconData icon, String tooltip) {
    final selected = _tool == toolKey;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: () => setState(() => _tool = toolKey),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(7),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: selected
                ? Theme.of(context).colorScheme.primaryContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 18,
            color: selected
                ? Theme.of(context).colorScheme.onPrimaryContainer
                : null,
          ),
        ),
      ),
    );
  }
}

class _WhiteboardPainter extends CustomPainter {
  final List<AIWhiteboardCommand> aiCommands;
  final double aiProgress;
  final int? selectedAiIndex;
  final List<StudentStroke> strokes;
  final bool darkBoard;

  _WhiteboardPainter({
    required this.aiCommands,
    required this.aiProgress,
    this.selectedAiIndex,
    required this.strokes,
    required this.darkBoard,
  });

  @override
  void paint(Canvas canvas, Size size) {
    _drawSubtleGrid(canvas, size);
    final total = aiCommands.length;
    if (total > 0) {
      final slice = 1.0 / total;
      for (int i = 0; i < total; i++) {
        final startT = i * slice;
        final localT = ((aiProgress - startT) / slice).clamp(0.0, 1.0);
        if (localT <= 0.0) continue;
        _drawAiCommand(canvas, size, aiCommands[i], localT);
        if (selectedAiIndex == i && localT >= 1.0) {
          _drawSelectionGlow(canvas, size, aiCommands[i]);
        }
      }
    }
    for (final stroke in strokes) {
      _drawStudentStroke(canvas, size, stroke);
    }
  }

  void _drawSelectionGlow(Canvas canvas, Size size, AIWhiteboardCommand cmd) {
    final glowPaint = Paint()
      ..color = const Color(0xFF22D3EE)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    if (cmd.type == 'node' && cmd.position != null) {
      final c = _pt(cmd.position!, size);
      final w = (cmd.width ?? 0.28) * size.width + 8;
      final h = (cmd.height ?? 0.14) * size.height + 8;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: w, height: h), const Radius.circular(12)),
        glowPaint,
      );
    } else if ((cmd.type == 'formula' || cmd.type == 'text') && cmd.position != null) {
      final c = _pt(cmd.position!, size);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: size.width * 0.48, height: 34), const Radius.circular(10)),
        glowPaint,
      );
    } else if (cmd.type == 'circle' && cmd.center != null && cmd.radius != null) {
      canvas.drawCircle(_pt(cmd.center!, size), cmd.radius! * math.min(size.width, size.height) + 6, glowPaint);
    }
  }

  void _drawSubtleGrid(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = darkBoard ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)
      ..strokeWidth = 1.0;
    const step = 28.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  Color _adaptColor(Color c) {
    if (!darkBoard) return c;
    // Brighten dark ink into vivid smartboard chalk/marker tones
    if (c.computeLuminance() < 0.32) {
      final hsl = HSLColor.fromColor(c);
      if (hsl.saturation < 0.2) {
        return const Color(0xFFF8FAFC);
      }
      return hsl.withLightness(0.76).withSaturation((hsl.saturation + 0.12).clamp(0.0, 1.0)).toColor();
    }
    return c;
  }

  Color _adaptFill(Color c) {
    if (!darkBoard) return c;
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness(0.22).toColor().withValues(alpha: 0.88);
  }

  Offset _pt(NormalizedPoint p, Size size) => Offset(p.x * size.width, p.y * size.height);

  void _drawPenTip(Canvas canvas, Offset pos, Color color) {
    // Soft teacher laser-pointer spotlight halo while drawing/writing
    canvas.drawCircle(
      pos,
      14.0,
      Paint()..color = color.withValues(alpha: 0.16),
    );
    canvas.drawCircle(
      pos,
      7.0,
      Paint()..color = color.withValues(alpha: 0.35),
    );
    canvas.drawCircle(pos, 3.5, Paint()..color = color);
  }

  void _drawAiCommand(Canvas canvas, Size size, AIWhiteboardCommand cmd, double t) {
    final inkColor = _adaptColor(cmd.color);
    final strokePaint = Paint()
      ..color = inkColor.withValues(alpha: (t * 1.4).clamp(0.0, 1.0))
      ..strokeWidth = cmd.strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    switch (cmd.type) {
      case 'line':
        if (cmd.start != null && cmd.end != null) {
          final p1 = _pt(cmd.start!, size);
          final p2 = Offset.lerp(p1, _pt(cmd.end!, size), t)!;
          canvas.drawLine(p1, p2, strokePaint);
          if (t < 1.0) _drawPenTip(canvas, p2, inkColor);
        }
        break;
      case 'arrow':
        if (cmd.start != null && cmd.end != null) {
          final p1 = _pt(cmd.start!, size);
          final fullEnd = _pt(cmd.end!, size);
          final p2 = Offset.lerp(p1, fullEnd, t)!;
          canvas.drawLine(p1, p2, strokePaint);
          if (t > 0.85) {
            _drawArrowHead(canvas, p1, p2, strokePaint);
          }
          if (t < 1.0) _drawPenTip(canvas, p2, inkColor);
        }
        break;
      case 'rect':
        if (cmd.start != null && cmd.width != null && cmd.height != null) {
          final topLeft = _pt(cmd.start!, size);
          final rect = Rect.fromLTWH(
            topLeft.dx,
            topLeft.dy,
            cmd.width! * size.width,
            cmd.height! * size.height,
          );
          if (cmd.fillColor != null) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(rect, const Radius.circular(6)),
              Paint()..color = _adaptFill(cmd.fillColor!).withValues(alpha: t),
            );
          }
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(6)),
            strokePaint,
          );
          if (t < 1.0) _drawPenTip(canvas, rect.bottomRight, inkColor);
        }
        break;
      case 'circle':
        if (cmd.center != null && cmd.radius != null) {
          final c = _pt(cmd.center!, size);
          final r = cmd.radius! * math.min(size.width, size.height);
          if (cmd.fillColor != null) {
            canvas.drawCircle(
                c, r * t, Paint()..color = _adaptFill(cmd.fillColor!).withValues(alpha: t));
          }
          canvas.drawArc(
            Rect.fromCircle(center: c, radius: r),
            -math.pi / 2,
            2 * math.pi * t,
            false,
            strokePaint,
          );
        }
        break;
      case 'node':
        if (cmd.position != null) {
          final center = _pt(cmd.position!, size);
          final w = (cmd.width ?? 0.28) * size.width;
          final h = (cmd.height ?? 0.14) * size.height;
          final scale = 0.85 + 0.15 * t;
          final rect = Rect.fromCenter(center: center, width: w * scale, height: h * scale);
          final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(10));
          final rawFill = cmd.fillColor ?? const Color(0xFFEFF6FF);
          canvas.drawRRect(
            rrect,
            Paint()..color = _adaptFill(rawFill).withValues(alpha: t),
          );
          canvas.drawRRect(rrect, strokePaint);
          if (cmd.text != null && t > 0.2) {
            final full = cmd.text!;
            final visLen = (full.length * ((t - 0.2) / 0.8).clamp(0.0, 1.0)).ceil().clamp(1, full.length);
            _drawCenteredText(
              canvas,
              full.substring(0, visLen),
              center,
              inkColor,
              maxWidth: w - 10,
              bold: true,
            );
          }
        }
        break;
      case 'formula':
        if (cmd.position != null && cmd.text != null) {
          final center = _pt(cmd.position!, size);
          final full = cmd.text!;
          final visLen = (full.length * t).ceil().clamp(1, full.length);
          final display = t < 1.0 ? '${full.substring(0, visLen)}|' : full;
          _drawCenteredText(
            canvas,
            display,
            center,
            darkBoard ? const Color(0xFFFDE68A) : cmd.color,
            maxWidth: size.width * 0.85,
            bold: true,
            fontSize: 14,
            pillFill: darkBoard ? const Color(0xFF451A03) : const Color(0xFFFEF3C7),
          );
        }
        break;
      case 'text':
      default:
        if (cmd.position != null && cmd.text != null) {
          final center = _pt(cmd.position!, size);
          final full = cmd.text!;
          final visLen = (full.length * t).ceil().clamp(1, full.length);
          final display = t < 1.0 ? '${full.substring(0, visLen)}|' : full;
          _drawCenteredText(canvas, display, center, inkColor, maxWidth: size.width * 0.85);
        }
        break;
    }
  }

  void _drawArrowHead(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    final angle = math.atan2(p2.dy - p1.dy, p2.dx - p1.dx);
    const arrowLen = 10.0;
    const arrowAngle = 0.45;
    final a1 = Offset(
      p2.dx - arrowLen * math.cos(angle - arrowAngle),
      p2.dy - arrowLen * math.sin(angle - arrowAngle),
    );
    final a2 = Offset(
      p2.dx - arrowLen * math.cos(angle + arrowAngle),
      p2.dy - arrowLen * math.sin(angle + arrowAngle),
    );
    canvas.drawLine(p2, a1, paint);
    canvas.drawLine(p2, a2, paint);
  }

  void _drawCenteredText(
    Canvas canvas,
    String text,
    Offset center,
    Color color, {
    required double maxWidth,
    bool bold = false,
    double fontSize = 12.5,
    Color? pillFill,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 3,
      ellipsis: '...',
    )..layout(maxWidth: math.max(40, maxWidth));

    if (pillFill != null) {
      final bg = Rect.fromCenter(
        center: center,
        width: tp.width + 18,
        height: tp.height + 10,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bg, const Radius.circular(8)),
        Paint()..color = pillFill,
      );
    }

    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  void _drawStudentStroke(Canvas canvas, Size size, StudentStroke stroke) {
    if (stroke.points.isEmpty) return;
    final paint = Paint()
      ..color = stroke.color
      ..strokeWidth = stroke.strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if ((stroke.tool == 'text' || stroke.tool == 'formula') && stroke.text != null) {
      _drawCenteredText(
        canvas,
        stroke.text!,
        _pt(stroke.points.first, size),
        stroke.color,
        maxWidth: size.width * 0.65,
        bold: true,
        pillFill: stroke.tool == 'formula' ? const Color(0xFFFEF3C7) : null,
      );
      return;
    }

    if (stroke.tool == 'pen' || stroke.tool == 'eraser') {
      if (stroke.points.length == 1) {
        canvas.drawCircle(
          _pt(stroke.points.first, size),
          stroke.strokeWidth / 2,
          paint..style = PaintingStyle.fill,
        );
        return;
      }
      final path = Path();
      final first = _pt(stroke.points.first, size);
      path.moveTo(first.dx, first.dy);
      for (int i = 1; i < stroke.points.length; i++) {
        final p = _pt(stroke.points[i], size);
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
      return;
    }

    if (stroke.points.length >= 2) {
      final p1 = _pt(stroke.points.first, size);
      final p2 = _pt(stroke.points.last, size);
      if (stroke.tool == 'line') {
        canvas.drawLine(p1, p2, paint);
      } else if (stroke.tool == 'arrow') {
        canvas.drawLine(p1, p2, paint);
        _drawArrowHead(canvas, p1, p2, paint);
      } else if (stroke.tool == 'rect') {
        canvas.drawRect(Rect.fromPoints(p1, p2), paint);
      } else if (stroke.tool == 'circle') {
        final center = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
        final radius = (p2 - p1).distance / 2;
        canvas.drawCircle(center, radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WhiteboardPainter oldDelegate) => true;
}
