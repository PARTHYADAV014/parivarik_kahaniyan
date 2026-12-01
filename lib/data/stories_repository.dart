import 'package:shared_preferences/shared_preferences.dart';

import 'story_item.dart';
import 'stories_batch_a.dart';
import 'stories_batch_b.dart';

/// Combines all story batches and provides helpers for filtering, searching,
/// and persisting favorite / read story identifiers.
class StoriesRepository {
  StoriesRepository._();

  static final StoriesRepository instance = StoriesRepository._();

  /// All 100 family-friendly stories combined from both batches.
  final List<StoryItem> allStories = [
    ...kStoriesBatchA,
    ...kStoriesBatchB,
  ];

  static const String _favoritesKey = 'favorite_story_ids';
  static const String _readKey = 'read_story_ids';

  /// Returns the list of all available story category names.
  List<String> get allCategories {
    final Set<String> categories = <String>{};
    for (final StoryItem story in allStories) {
      categories.add(story.category);
    }
    return categories.toList()..sort();
  }

  /// Returns stories that belong to the given [category].
  /// Pass an empty string to return all stories.
  List<StoryItem> storiesByCategory(String category) {
    if (category.isEmpty) {
      return List<StoryItem>.from(allStories);
    }
    return allStories
        .where((StoryItem story) => story.category == category)
        .toList();
  }

  /// Returns stories whose title, text, or category contains [query]
  /// (case-insensitive).
  List<StoryItem> searchStories(String query) {
    final String lower = query.trim().toLowerCase();
    if (lower.isEmpty) {
      return List<StoryItem>.from(allStories);
    }
    return allStories.where((StoryItem story) {
      return story.title.toLowerCase().contains(lower) ||
          story.text.toLowerCase().contains(lower) ||
          story.category.toLowerCase().contains(lower);
    }).toList();
  }

  /// Loads the set of favorite story identifiers from storage.
  Future<Set<int>> loadFavorites() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String> raw = prefs.getStringList(_favoritesKey) ?? <String>[];
    return raw.map((String id) => int.tryParse(id) ?? 0).toSet();
  }

  /// Persists the given set of favorite story identifiers.
  Future<void> saveFavorites(Set<int> ids) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _favoritesKey,
      ids.map((int id) => id.toString()).toList(),
    );
  }

  /// Loads the set of read story identifiers from storage.
  Future<Set<int>> loadReadStories() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String> raw = prefs.getStringList(_readKey) ?? <String>[];
    return raw.map((String id) => int.tryParse(id) ?? 0).toSet();
  }

  /// Persists the given set of read story identifiers.
  Future<void> saveReadStories(Set<int> ids) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _readKey,
      ids.map((int id) => id.toString()).toList(),
    );
  }
}
