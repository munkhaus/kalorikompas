/// Reusable AI Proxy safety guards:
/// 1. NumericGroundingGuard (prevents LLM numeric hallucination in Finance/Investing apps)
/// 2. AgeReadabilityGuard (enforces child-level sentence length & anti-AI-slop cliché checks)
library;

class NumericGroundingGuard {
  static final RegExp _numberPattern = RegExp(r'\b\d+(?:[.,]\d+)?\b');

  /// Returns numbers mentioned in [narrative] that are absent from [groundedNumbers].
  static List<String> findUngroundedNumbers({
    required String narrative,
    required Set<String> groundedNumbers,
  }) {
    final ungrounded = <String>[];
    for (final match in _numberPattern.allMatches(narrative)) {
      final token = match.group(0)!;
      if (!groundedNumbers.contains(token)) {
        ungrounded.add(token);
      }
    }
    return ungrounded;
  }
}

enum ChildAgeBand { ages2To4, ages5To7, ages8To10 }

class AgeReadabilityGuard {
  static int maxWordsPerSentence(ChildAgeBand band) {
    switch (band) {
      case ChildAgeBand.ages2To4:
        return 8;
      case ChildAgeBand.ages5To7:
        return 15;
      case ChildAgeBand.ages8To10:
        return 22;
    }
  }

  /// Checks whether [text] stays within target sentence length and avoids [bannedCliches].
  static List<String> evaluate({
    required String text,
    required ChildAgeBand band,
    List<String> bannedCliches = const [],
  }) {
    final issues = <String>[];
    final maxWords = maxWordsPerSentence(band);
    final sentences = text
        .split(RegExp(r'[.!?]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);

    for (final s in sentences) {
      final count = s.split(RegExp(r'\s+')).length;
      if (count > maxWords) {
        issues.add('Sentence too long ($count > $maxWords words): "$s"');
      }
    }
    final lower = text.toLowerCase();
    for (final cliche in bannedCliches) {
      if (lower.contains(cliche.toLowerCase())) {
        issues.add('Banned AI cliché detected: "$cliche"');
      }
    }
    return issues;
  }
}
