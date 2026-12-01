/// Represents a single family-friendly story in the application.
library;

class StoryItem {
  final int id;
  final String title;
  final String category;
  final String text;

  const StoryItem({
    required this.id,
    required this.title,
    required this.category,
    required this.text,
  });
}
