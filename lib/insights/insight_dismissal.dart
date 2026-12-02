/// Состояние «Скрыть на сегодня» хранится в основной базе приложения.
abstract interface class InsightDismissalStore {
  Future<bool> isHidden(DateTime localDay);
  Future<void> hide(DateTime localDay);
  Future<void> unhide(DateTime localDay);
}
