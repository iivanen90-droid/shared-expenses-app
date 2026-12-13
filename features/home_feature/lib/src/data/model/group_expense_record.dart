import 'package:objectbox/objectbox.dart';

@Entity()
class GroupExpenseRecord {
  GroupExpenseRecord({
    this.id = 0,
    required this.stableId,
    required this.groupStableId,
    required this.categoryEmoji,
    this.categoryId,
    required this.title,
    required this.payerIndex,
    required this.payerName,
    required this.day,
    required this.amountInMinorUnits,
    required this.currencyCode,
    required this.splitParticipantIndices,
    this.transferRecipientIndex,
    this.transferRecipientName,
  });

  @Id()
  int id;
  @Unique()
  String stableId;
  @Index()
  String groupStableId;
  String categoryEmoji;
  @Index()
  int? categoryId;
  String title;
  int payerIndex;
  String payerName;
  // Calendar days use UTC midnight to stay unchanged after a timezone change.
  @Property(type: PropertyType.date)
  DateTime day;
  int amountInMinorUnits;
  String currencyCode;
  // Equal shares are derived from the amount and this ordered list.
  @Property(type: PropertyType.intVector)
  List<int> splitParticipantIndices;
  int? transferRecipientIndex;
  String? transferRecipientName;
}
