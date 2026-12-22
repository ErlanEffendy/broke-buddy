/// Bundled SVG group icons. Keys are stored in `expense_groups.iconKey`.
class GroupIconOption {
  final String key;
  final String category;

  const GroupIconOption(this.key, this.category);

  String get assetPath => 'assets/icons/groups/$key.svg';
}

const List<GroupIconOption> groupIconOptions = [
  GroupIconOption('utensils', 'food'),
  GroupIconOption('coffee', 'food'),
  GroupIconOption('groceries', 'food'),
  GroupIconOption('car', 'transport'),
  GroupIconOption('motorcycle', 'transport'),
  GroupIconOption('bus', 'transport'),
  GroupIconOption('fuel', 'transport'),
  GroupIconOption('home', 'home'),
  GroupIconOption('bills', 'home'),
  GroupIconOption('bolt', 'home'),
  GroupIconOption('wifi', 'home'),
  GroupIconOption('shopping_bag', 'shopping'),
  GroupIconOption('cart', 'shopping'),
  GroupIconOption('shirt', 'shopping'),
  GroupIconOption('gift', 'shopping'),
  GroupIconOption('heart', 'health'),
  GroupIconOption('dumbbell', 'health'),
  GroupIconOption('movie', 'leisure'),
  GroupIconOption('gamepad', 'leisure'),
  GroupIconOption('plane', 'leisure'),
  GroupIconOption('book', 'leisure'),
  GroupIconOption('pets', 'other'),
  GroupIconOption('education', 'other'),
  GroupIconOption('savings', 'other'),
  GroupIconOption('other', 'other'),
];

String? groupIconAsset(String? key) {
  if (key == null || key.isEmpty) return null;
  for (final option in groupIconOptions) {
    if (option.key == key) return option.assetPath;
  }
  return null;
}

const String starterIconFood = 'utensils';
const String starterIconTransport = 'bus';
const String starterIconHome = 'home';
const String starterIconShopping = 'shopping_bag';
const String starterIconMisc = 'other';
