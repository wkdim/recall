final _clozePattern = RegExp(r'\{\{c::(.*?)\}\}');

/// Whether a template contains at least one cloze marker - used to warn a
/// user who ticks "cloze" but forgets the `{{c::...}}` syntax.
bool hasClozeMarker(String template) => _clozePattern.hasMatch(template);

/// The question view: every `{{c::answer}}` span replaced with a blank,
/// so the hidden part reads as something to recall, not just missing text.
String maskCloze(String template) {
  return template.replaceAllMapped(_clozePattern, (_) => '[...]');
}

/// The answer view: every `{{c::answer}}` span replaced with just the
/// answer text, so the full sentence reads naturally once revealed.
String revealCloze(String template) {
  return template.replaceAllMapped(_clozePattern, (m) => m.group(1) ?? '');
}

/// The answer view in pieces, so the UI can make the recalled words stand
/// out from the sentence around them. Joined together they read exactly
/// like [revealCloze].
List<({String text, bool isAnswer})> splitCloze(String template) {
  final parts = <({String text, bool isAnswer})>[];
  var end = 0;
  for (final m in _clozePattern.allMatches(template)) {
    if (m.start > end) parts.add((text: template.substring(end, m.start), isAnswer: false));
    parts.add((text: m.group(1) ?? '', isAnswer: true));
    end = m.end;
  }
  if (end < template.length) parts.add((text: template.substring(end), isAnswer: false));
  return parts;
}
