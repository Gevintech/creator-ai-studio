import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

// ---------- small building blocks ----------

class Group extends StatelessWidget {
  const Group(this.title, this.children, {super.key, this.note});
  final String title;
  final String? note;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(title.toUpperCase(), style: const TextStyle(fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.w700, color: C.muted)),
          ),
          Material(
            color: C.card,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: Column(children: children),
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(note!, style: const TextStyle(fontSize: 12, color: C.muted, height: 1.4)),
            ),
        ]),
      );
}

class Toggle extends StatelessWidget {
  const Toggle(this.label, this.value, this.onChanged, {super.key, this.sub});
  final String label;
  final String? sub;
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) => SwitchListTile(
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: sub == null ? null : Text(sub!, style: const TextStyle(color: C.muted, fontSize: 12)),
        value: value,
        onChanged: onChanged,
      );
}

/// A text field that edits one draft key. Keeps its own controller in sync when the draft
/// changes from elsewhere (reload or discard).
class DraftField extends StatefulWidget {
  const DraftField(this.label, this.value, this.onChanged,
      {super.key, this.number = false, this.lines = 1, this.hint, this.help, this.mono = false});
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final bool number;
  final int lines;
  final String? hint;
  final String? help;
  final bool mono;
  @override
  State<DraftField> createState() => _DraftFieldState();
}

class _DraftFieldState extends State<DraftField> {
  late final _c = TextEditingController(text: widget.value);
  @override
  void didUpdateWidget(DraftField old) {
    super.didUpdateWidget(old);
    if (widget.value != _c.text) _c.text = widget.value;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: TextField(
          controller: _c,
          onChanged: widget.onChanged,
          minLines: 1,
          maxLines: widget.lines,
          keyboardType: widget.number ? TextInputType.number : (widget.lines > 1 ? TextInputType.multiline : TextInputType.text),
          inputFormatters: widget.number ? [FilteringTextInputFormatter.digitsOnly] : null,
          style: widget.mono ? const TextStyle(fontFamily: 'monospace', fontSize: 13) : null,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint,
            helperText: widget.help,
            helperMaxLines: 3,
            filled: true,
            fillColor: C.card2,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
      );
}

class NumberStepper extends StatelessWidget {
  const NumberStepper(this.label, this.value, this.min, this.max, this.onChanged, {super.key, this.unit = '', this.sub});
  final String label;
  final String unit;
  final String? sub;
  final int value, min, max;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: sub == null ? null : Text(sub!, style: const TextStyle(color: C.muted, fontSize: 12)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'Less', onPressed: value > min ? () => onChanged(value - 1) : null, icon: const Icon(Icons.remove_circle_outline_rounded)),
          SizedBox(width: 56, child: Text('$value$unit', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800))),
          IconButton(tooltip: 'More', onPressed: value < max ? () => onChanged(value + 1) : null, icon: const Icon(Icons.add_circle_outline_rounded, color: C.lime)),
        ]),
      );
}

int toInt(String v) => int.tryParse(v) ?? 0;

String ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}


String hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Coloured dot + label, e.g. "Healthy".
class StatusLine extends StatelessWidget {
  const StatusLine(this.label, this.color, {super.key, this.busy = false});
  final String label;
  final Color color;
  final bool busy;
  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(Icons.circle, size: 10, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: TextStyle(fontWeight: FontWeight.w800, color: color))),
        if (busy) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
      ]);
}

/// Small number tile.
class StatBox extends StatelessWidget {
  const StatBox(this.label, this.value, {super.key, this.color = C.text});
  final String label;
  final String value;
  final Color color;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: C.muted)),
          ]),
        ),
      );
}

void toast(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? const Color(0xFF5A1D1D) : C.card2));
}
