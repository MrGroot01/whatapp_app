import '../services/status_service.dart';

class StatusEntry {
  final StatusContact contact;
  final List<StatusItem> items;

  const StatusEntry(this.contact, this.items);

  int get unseen =>
      items.where((i) => !i.seenBy(StatusService.myUid)).length;

  int get latest => items.last.createdAt;
}