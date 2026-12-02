/// Версия и общие правила схемы основной локальной базы.
///
/// Версия базы живёт отдельно от версий каталогов: шкалы и активности
/// добавляют свои таблицы, но номер схемы `entries.db` принадлежит всему
/// хранилищу.
abstract final class EntrySchema {
  static const version = 15;

  static const dismissalsTable =
      'CREATE TABLE dismissals (day TEXT PRIMARY KEY NOT NULL)';
  static const dismissalsTableIfNotExists =
      'CREATE TABLE IF NOT EXISTS dismissals (day TEXT PRIMARY KEY NOT NULL)';

  /// Канонический локальный день: `yyyy-MM-dd`, без времени и часового пояса.
  static String formatDay(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  /// Приводит старый `${year}-${month}-${day}` к каноническому виду.
  /// Возвращает null для несуществующей или неоднозначной даты.
  static String? normalizeDay(String value) {
    final parts = value.split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null ||
        month == null ||
        day == null ||
        year < 1 ||
        year > 9999) {
      return null;
    }
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return formatDay(parsed);
  }

  static bool isValidDay(Object? value) =>
      value is String && normalizeDay(value) == value;
}
