/// Состояние «Скрыть на сегодня» хранится в основной базе приложения.
///
/// `isHidden/hide/unhide` управляют скрытием всего блока на локальный день
/// (таблица `dismissals`). Скрытие отдельной карточки хранится отдельно
/// (`insight_card_dismissals`) и не удаляет мысль и её историю.
abstract interface class InsightDismissalStore {
  Future<bool> isHidden(DateTime localDay);
  Future<void> hide(DateTime localDay);
  Future<void> unhide(DateTime localDay);

  Future<Set<int>> readHiddenCards(DateTime localDay);
  Future<bool> isCardHidden(int insightId, DateTime localDay);
  Future<void> hideCard(int insightId, DateTime localDay);
  Future<void> unhideCard(int insightId, DateTime localDay);
}
