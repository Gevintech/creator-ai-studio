import 'package:flutter/material.dart';

import '../admin_state.dart';
import '../backend.dart';
import '../theme.dart';
import 'widgets.dart';

/// What the composer starts with (e.g. from a match's 📣 button).
class PushPrefill {
  final String title, body, target, targetId;
  const PushPrefill({this.title = '', this.body = '', this.target = 'all', this.targetId = ''});
}

const _targets = {
  'all': ('Everyone', Icons.public_rounded, 'Every phone with ScoreMate (that opened it once)'),
  'news': ('News', Icons.newspaper_rounded, 'People who left "News & updates" on'),
  'team': ('Team', Icons.shield_rounded, 'Followers of one team'),
  'match': ('Match', Icons.sports_soccer_rounded, 'People following either team or with the match bell on'),
};

/// Compose a push notification and see what was sent.
class PushSection extends StatefulWidget {
  const PushSection({super.key, this.prefill = const PushPrefill()});
  final PushPrefill prefill;
  @override
  State<PushSection> createState() => _PushSectionState();
}

class _PushSectionState extends State<PushSection> {
  late final _title = TextEditingController(text: widget.prefill.title);
  late final _body = TextEditingController(text: widget.prefill.body);
  late final _targetId = TextEditingController(text: widget.prefill.targetId);
  final _link = TextEditingController();
  late String _target = widget.prefill.target;
  DateTime? _sendAt;
  bool _sending = false;

  @override
  void dispose() {
    for (final c in [_title, _body, _targetId, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _problem {
    if (_title.text.trim().isEmpty) return 'Add a title';
    if (_title.text.trim().length > 120) return 'Title is too long (120 max)';
    if (_body.text.trim().length > 400) return 'Message is too long (400 max)';
    if ((_target == 'team' || _target == 'match') && !RegExp(r'^\d{1,12}$').hasMatch(_targetId.text.trim())) {
      return _target == 'team' ? 'Enter the team id (numbers)' : 'Enter the match id (numbers)';
    }
    if (_link.text.trim().isNotEmpty && !_link.text.trim().startsWith('https://')) return 'Links must start with https://';
    return null;
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 30)), initialDate: _sendAt ?? now);
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_sendAt ?? now.add(const Duration(hours: 1))));
    if (t == null) return;
    setState(() => _sendAt = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _send(AdminState s) async {
    final who = _targets[_target]!.$1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(_sendAt == null ? 'Send now?' : 'Schedule?'),
        content: Text('"${_title.text.trim()}" to ${who.toLowerCase()}${_target == 'team' || _target == 'match' ? ' ${_targetId.text.trim()}' : ''}'
            '${_sendAt == null ? '' : ' on ${_sendAt!.day}/${_sendAt!.month} at ${hhmm(_sendAt!)}'}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Send')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _sending = true);
    final err = await s.queuePush(
      title: _title.text,
      body: _body.text,
      target: _target,
      targetId: _targetId.text,
      link: _link.text,
      sendAt: _sendAt,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (err == null) {
      _title.clear();
      _body.clear();
      _link.clear();
      setState(() => _sendAt = null);
      toast(context, 'Queued. Phones get it within a minute${s.notifier?.running == true ? '' : ' once the notifier is running'}.');
    } else {
      toast(context, err, error: true);
    }
  }

  InputDecoration _dec(String label, {String? hint, String? help}) => InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: help,
        helperMaxLines: 2,
        filled: true,
        fillColor: C.card2,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final problem = _problem;
    final live = s.primary?.matches ?? const <LiveMatch>[];
    return RefreshIndicator(
      onRefresh: s.refreshPush,
      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        Group('New notification', [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in _targets.entries)
                ChoiceChip(
                  label: Text(e.value.$1),
                  avatar: Icon(e.value.$2, size: 16, color: _target == e.key ? C.bg : C.muted2),
                  selected: _target == e.key,
                  selectedColor: C.lime,
                  labelStyle: TextStyle(color: _target == e.key ? C.bg : C.text, fontWeight: FontWeight.w700),
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _target = e.key),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Text(_targets[_target]!.$3, style: const TextStyle(color: C.muted, fontSize: 12)),
          ),
          if (_target == 'team' || _target == 'match')
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: TextField(
                controller: _targetId,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: _dec(_target == 'team' ? 'Team id' : 'Match id',
                    help: _target == 'team' ? 'Pick a team from a live match below, or use the id from the football API.' : 'Use 📣 on Live matches to fill this in.'),
              ),
            ),
          if (_target == 'team' && live.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                children: [
                  for (final m in live.take(15))
                    for (final (name, id) in [(m.home, m.homeId), (m.away, m.awayId)])
                      if (id.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ActionChip(label: Text(name), onPressed: () => setState(() => _targetId.text = id)),
                        ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: TextField(controller: _title, maxLength: 120, onChanged: (_) => setState(() {}), decoration: _dec('Title', hint: 'e.g. Derby day: Arsenal v Spurs at 17:30')),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: TextField(controller: _body, maxLength: 400, minLines: 2, maxLines: 5, onChanged: (_) => setState(() {}), decoration: _dec('Message')),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: TextField(controller: _link, onChanged: (_) => setState(() {}), decoration: _dec('Link (optional)', hint: 'https://…')),
          ),
          SwitchListTile(
            title: const Text('Schedule for later', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(_sendAt == null ? 'Sends within a minute' : 'Sends ${_sendAt!.day}/${_sendAt!.month} at ${hhmm(_sendAt!)}',
                style: const TextStyle(color: C.muted, fontSize: 12)),
            value: _sendAt != null,
            onChanged: (v) => v ? _pickTime() : setState(() => _sendAt = null),
          ),
          // Preview, roughly as Android shows it.
          Container(
            margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFF1E252E), borderRadius: BorderRadius.circular(16)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: C.lime, borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.sports_soccer_rounded, size: 18, color: C.bg),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('ScoreMate · now', style: TextStyle(fontSize: 11, color: C.muted)),
                  const SizedBox(height: 2),
                  Text(_title.text.trim().isEmpty ? 'Title' : _title.text.trim(), style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (_body.text.trim().isNotEmpty) Text(_body.text.trim(), maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted2, fontSize: 13)),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Row(children: [
              Expanded(child: Text(problem ?? '', style: const TextStyle(color: C.amber, fontSize: 12))),
              FilledButton.icon(
                onPressed: problem != null || _sending ? null : () => _send(s),
                style: FilledButton.styleFrom(backgroundColor: C.lime, foregroundColor: C.bg, shape: const StadiumBorder()),
                icon: _sending
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: C.bg))
                    : Icon(_sendAt == null ? Icons.send_rounded : Icons.schedule_send_rounded),
                label: Text(_sendAt == null ? 'Send' : 'Schedule', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        ], note: 'Keep pushes useful and rare: too many make people turn notifications off. Play policy also bans misleading or ad-like pushes.'),
        Group('History', [
          if (s.history.isEmpty)
            ListTile(title: Text(s.loadingPush ? 'Loading…' : 'Nothing sent yet'), subtitle: const Text('Pull down to refresh', style: TextStyle(color: C.muted))),
          for (final h in s.history) _HistoryRow(item: h),
        ]),
      ]),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.item});
  final PushItem item;
  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final h = item;
    final (label, color) = switch (h.status) {
      'sent' => ('Sent', C.lime),
      'error' => ('Failed', C.live),
      _ => (h.sendAt != null && h.sendAt!.isAfter(DateTime.now()) ? 'Scheduled ${h.sendAt!.day}/${h.sendAt!.month} ${hhmm(h.sendAt!)}' : 'Waiting', C.amber),
    };
    final when = h.sentAt ?? h.createdAt;
    return ListTile(
      title: Text(h.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        '${_targets[h.target]?.$1 ?? h.target}${h.targetId.isEmpty ? '' : ' ${h.targetId}'}'
        '${when == null ? '' : ' · ${ago(when)}'}${h.error.isEmpty ? '' : ' · ${h.error}'}',
        maxLines: 2,
        style: const TextStyle(color: C.muted, fontSize: 12),
      ),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
        if (h.status == 'pending')
          IconButton(
            tooltip: 'Cancel',
            icon: const Icon(Icons.close_rounded, color: C.muted),
            onPressed: () async {
              final err = await s.cancelPush(h.id);
              if (context.mounted) toast(context, err ?? 'Cancelled', error: err != null);
            },
          ),
      ]),
    );
  }
}
