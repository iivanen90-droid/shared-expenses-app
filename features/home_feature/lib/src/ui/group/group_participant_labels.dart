List<String> groupParticipantLabels(List<String> participants) {
  final countsByName = <String, int>{};
  for (final name in participants) {
    final count = countsByName[name] ?? 0;
    countsByName[name] = count + 1;
  }

  final labels = <String>[];
  for (final (index, name) in participants.indexed) {
    final isUniqueName = countsByName[name] == 1;
    labels.add(isUniqueName ? name : '$name (${index + 1})');
  }
  return labels;
}
