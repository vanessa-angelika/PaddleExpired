class DateExtractor {
  static String extractDateWithRegex(String text) {
    text = text.toUpperCase();

    // ====================================================================
    // TAHAP 1: KOREKSI TYPO & PEMISAHAN KARAKTER MENEMPEL
    // ====================================================================
    // Koreksi typo dasar dulu (Penting ditaruh paling atas!)
    text = text.replaceAll(RegExp(r'[OQ@DU]'), '0');
    text = text.replaceAll(RegExp(r'[IIL|\]]'), '1');
    text = text.replaceAll(RegExp(r'[Z]'), '2');
    text = text.replaceAll(RegExp(r'[S]'), '5');
    text = text.replaceAll(RegExp(r'[B]'), '8');
    text = text.replaceAll(RegExp(r'[G]'), '6');
    text = text.replaceAll(RegExp(r'[A]'), '4');
    text = text.replaceAll(RegExp(r'[?]'), '7');

    // Paksa pisahkan huruf dan angka yang menempel tanpa spasi.
    text = text.replaceAllMapped(RegExp(r'([A-Z]+)(\d+)'), (m) => '${m.group(1)} ${m.group(2)}');
    text = text.replaceAllMapped(RegExp(r'(\d+)([A-Z]+)'), (m) => '${m.group(1)} ${m.group(2)}');

    // ====================================================================
    // TAHAP 2: PEMBURU KATA KUNCI (TARGETING)
    // ====================================================================
    // Karena sudah dipisah, AI pasti bisa menemukan kata "EXP" dengan mudah.
    final keywordRegex = RegExp(r'\b(EXPIRED DATE|EXP DATE|EXP\.|EXP|ED|BEST BEFORE|BAIK SEBELUM|BBE|BBF)\b');
    final matches = keywordRegex.allMatches(text);
    if (matches.isNotEmpty) {
      // Potong teks, buang semua tulisan di depan kata kunci (Termasuk tanggal produksi)
      text = text.substring(matches.last.start);
    }

    // ====================================================================
    // TAHAP 3: BERSIHKAN KATA-KATA SAMPAH
    // ====================================================================
    List<String> keywordsToRemove = [
      'BEST BEFORE', 'BAIK DIGUNAKAN SEBELUM', 'BAIK SEBELUM', 'EXPIRED DATE',
      'EXP DATE', 'EXP.', 'EXP', 'ED', 'BBF', 'BBE', 'BB', 'BE', 'MFG', 'PROD', 'PRD', 'E', 'DATE', 'DIPRODUKSI OLEH'
    ];
    for (String keyword in keywordsToRemove) {
      text = text.replaceAll(keyword, ' ');
    }

    // Bersihkan sisa alfabet yang tidak berguna menjadi spasi
    text = text.replaceAll(RegExp(r'[A-Z]'), ' ');

    // ====================================================================
    // TAHAP 4: FUNGSI INTERNAL PENCARI POLA TANGGAL
    // ====================================================================
    String findDate(String input) {
      DateTime? bestParsedDate;
      bool bestIsMonthYearOnly = true;
      String finalDateText = "";

      const String sep = r'[\s\.\-\/:\x7c;,]+';

      final List<_DatePattern> patterns = [
        // Pola 1: DD MM YYYY atau DD MM YY standar
        _DatePattern(
            RegExp('\\b(\\d{1,2})$sep(\\d{1,2})$sep(\\d{4}|\\d{2})\\b'),
                (m) {
              int d = int.parse(m.group(1)!);
              int mth = int.parse(m.group(2)!);
              int yr = int.parse(m.group(3)!);
              if (yr < 100) yr += 2000;
              return _RawDate(d, mth, yr, false);
            }
        ),
        // Pola 2: YYYY MM DD
        _DatePattern(
          RegExp('\\b(\\d{4})$sep(\\d{1,2})$sep(\\d{1,2})\\b'),
              (m) => _RawDate(int.parse(m.group(3)!), int.parse(m.group(2)!), int.parse(m.group(1)!), false),
        ),
        // Pola 3: MM YYYY Parsial
        _DatePattern(
          RegExp('\\b(\\d{1,2})$sep(\\d{4})\\b'),
              (m) => _RawDate(1, int.parse(m.group(1)!), int.parse(m.group(2)!), true),
        ),
        // Pola 4: DDMMYYYY Padat Berderet Kontinu
        _DatePattern(
          RegExp(r'\b(\d{2})(\d{2})(\d{4})\b'),
              (m) => _RawDate(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!), false),
        ),
        // Pola 5: DDMMYY Padat Berderet Kontinu
        _DatePattern(
          RegExp(r'\b(\d{2})(\d{2})(\d{2})\b'),
              (m) => _RawDate(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!) + 2000, false),
        ),
        // Pola 6: MMYY Tanpa Spasi
        _DatePattern(
          RegExp(r'\b(0[1-9]|1[0-2])([2-4]\d)\b'),
              (m) => _RawDate(1, int.parse(m.group(1)!), int.parse(m.group(2)!) + 2000, true),
        ),
        // Pola 7: Campuran Padat di depan, Pemisah di belakang
        _DatePattern(
          RegExp('\\b(\\d{2})(\\d{2})$sep(\\d{4})\\b'),
              (m) => _RawDate(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!), false),
        ),
        // Pola 8: YYYYMMDD Padat Berderet Kontinu (Format Asia Timur/Korea)
        _DatePattern(
          RegExp(r'\b(\d{4})(\d{2})(\d{2})\b'),
              (m) => _RawDate(int.parse(m.group(3)!), int.parse(m.group(2)!), int.parse(m.group(1)!), false),
        ),
      ];

      for (var p in patterns) {
        for (Match match in p.regex.allMatches(input)) {
          try {
            final rawDate = p.parser(match);
            int day = rawDate.day;
            int month = rawDate.month;
            int year = rawDate.year;

            // Buang bulan/hari yang tidak masuk akal
            if (month < 1 || month > 12 || day < 1 || day > 31) continue;

            // Batasi deteksi tahun (2026 s.d 2040)
            if (year >= 2026 && year <= 2040) {
              DateTime parsedDate = DateTime(year, month, day);

              if (bestParsedDate == null ||
                  (!rawDate.isMonthYearOnly && bestIsMonthYearOnly) ||
                  (rawDate.isMonthYearOnly == bestIsMonthYearOnly && parsedDate.isAfter(bestParsedDate))) {

                bestParsedDate = parsedDate;
                bestIsMonthYearOnly = rawDate.isMonthYearOnly;

                // --- PERBAIKAN NORMALISASI TANGGAL 1 ---
                // Jika AI hanya mendeteksi Bulan & Tahun, otomatis paksa menjadi format lengkap dengan "01"
                finalDateText = rawDate.isMonthYearOnly
                    ? "01 / ${month.toString().padLeft(2, '0')} / $year"
                    : "${day.toString().padLeft(2, '0')} / ${month.toString().padLeft(2, '0')} / $year";
              }
            }
          } catch (_) {}
        }
        if (finalDateText.isNotEmpty && !bestIsMonthYearOnly) break;
      }
      return finalDateText;
    }

    // ====================================================================
    // STRATEGI MULTI-PASS EXECUTION
    // ====================================================================
    String result = findDate(text);
    if (result.isEmpty) {
      String joinedText = text;
      for (int i = 0; i < 2; i++) {
        joinedText = joinedText.replaceAllMapped(RegExp(r'(\d)\s+(\d)'), (m) => '${m.group(1)}${m.group(2)}');
      }
      result = findDate(joinedText);
    }

    return result.isEmpty ? "Format tanggal tidak dikenali" : result;
  }
}

class _DatePattern {
  final RegExp regex;
  final _RawDate Function(Match) parser;
  _DatePattern(this.regex, this.parser);
}

class _RawDate {
  final int day;
  final int month;
  final int year;
  final bool isMonthYearOnly;
  _RawDate(this.day, this.month, this.year, this.isMonthYearOnly);
}