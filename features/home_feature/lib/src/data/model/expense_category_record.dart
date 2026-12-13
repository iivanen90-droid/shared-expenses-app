import 'package:objectbox/objectbox.dart';

@Entity()
class ExpenseCategoryRecord {
  ExpenseCategoryRecord({
    this.id = 0,
    required this.name,
    required this.emoji,
    required this.position,
    this.isBuiltIn = false,
    this.isRemoved = false,
  });

  @Id()
  int id;
  String name;
  String emoji;
  int position;
  bool isBuiltIn;
  bool isRemoved;
}
