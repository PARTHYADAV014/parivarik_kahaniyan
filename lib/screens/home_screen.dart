import 'package:flutter/material.dart';

import '../data/stories_repository.dart';
import '../data/story_item.dart';
import '../storage/portal_prefs.dart';
import 'story_reader_screen.dart';
import 'web_portal_screen.dart';

/// The home screen of the application.
///
/// Displays a search field, category chips, and a list of story preview cards.
/// Typing the access PIN into the search field unlocks the web portal.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  final StoriesRepository _repo = StoriesRepository.instance;
  final PortalPrefs _prefs = PortalPrefs.instance;

  String _accessPin = PortalPrefs.defaultAccessPin;
  String _selectedCategory = '';
  bool _showFavorites = false;

  Set<int> _favoriteIds = <int>{};
  Set<int> _readIds = <int>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initPrefs();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _reloadAccessPin();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _initPrefs() async {
    await _prefs.init();
    await _reloadAccessPin();
    await _reloadUserData();
  }

  Future<void> _reloadAccessPin() async {
    if (!mounted) return;
    setState(() {
      _accessPin = _prefs.accessPin;
    });
  }

  Future<void> _reloadUserData() async {
    final Set<int> favs = await _repo.loadFavorites();
    final Set<int> read = await _repo.loadReadStories();
    if (!mounted) return;
    setState(() {
      _favoriteIds = favs;
      _readIds = read;
    });
  }

  void _onSearchChanged(String value) {
    // Unlock the web portal if the typed text matches the access PIN.
    if (value == _accessPin) {
      _searchController.clear();
      _searchFocus.unfocus();
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (BuildContext context) => const WebPortalScreen(),
        ),
      );
      return;
    }
    setState(() {});
  }

  void _onChipTap(String category) {
    setState(() {
      if (category == '') {
        _selectedCategory = '';
        _showFavorites = false;
      } else if (category == 'Favorites') {
        _showFavorites = true;
        _selectedCategory = '';
      } else {
        _selectedCategory = category;
        _showFavorites = false;
      }
    });
  }

  List<StoryItem> get _visibleStories {
    final String query = _searchController.text.trim();
    List<StoryItem> list;

    if (_showFavorites) {
      list = _repo.allStories
          .where((StoryItem s) => _favoriteIds.contains(s.id))
          .toList();
    } else if (_selectedCategory.isNotEmpty) {
      list = _repo.storiesByCategory(_selectedCategory);
    } else {
      list = List<StoryItem>.from(_repo.allStories);
    }

    if (query.isNotEmpty && query != _accessPin) {
      final String lower = query.toLowerCase();
      list = list.where((StoryItem s) {
        return s.title.toLowerCase().contains(lower) ||
            s.text.toLowerCase().contains(lower) ||
            s.category.toLowerCase().contains(lower);
      }).toList();
    }

    return list;
  }

  String _previewOf(StoryItem story) {
    final String clean = story.text.replaceAll('\n', ' ').trim();
    if (clean.length <= 100) return clean;
    return '${clean.substring(0, 100)}...';
  }

  @override
  Widget build(BuildContext context) {
    final List<String> categories = _repo.allCategories;
    final List<StoryItem> visible = _visibleStories;
    final int readCount = _readIds.length;

    return Scaffold(
      backgroundColor: const Color(0xFFFFF8E1),
      appBar: AppBar(
        backgroundColor: Colors.deepOrange,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '100 Family Kahaniyan',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              '100% Parivarik aur Prernadayak Kahaniyan',
              style: TextStyle(fontSize: 12, color: Colors.orange[100]),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Search field
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocus,
              onChanged: _onSearchChanged,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              keyboardType: TextInputType.visiblePassword,
              decoration: InputDecoration(
                hintText: 'Search kahani, title or category...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
            ),
          ),

          // Progress badge
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12.0),
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.deepOrange[50],
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Read: $readCount / 100',
                  style: const TextStyle(
                    color: Colors.deepOrange,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ),

          // Category chips
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                _buildChip('All (100)', ''),
                _buildChip('Favorites', 'Favorites'),
                for (final String cat in categories) _buildChip(cat, cat),
              ],
            ),
          ),

          const Divider(height: 1),

          // Story list
          Expanded(
            child: visible.isEmpty
                ? const Center(child: Text('No kahaniyan found.'))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: visible.length,
                    itemBuilder: (BuildContext context, int index) {
                      final StoryItem story = visible[index];
                      final bool isRead = _readIds.contains(story.id);
                      final bool isFav = _favoriteIds.contains(story.id);
                      return Card(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListTile(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (BuildContext context) =>
                                    StoryReaderScreen(
                                  initialIndex: _repo.allStories
                                      .indexWhere((StoryItem s) =>
                                          s.id == story.id),
                                ),
                              ),
                            ).then((_) => _reloadUserData());
                          },
                          leading: CircleAvatar(
                            backgroundColor: Colors.deepOrange,
                            child: Text(
                              '#${story.id}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          title: Text(
                            story.title,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            _previewOf(story),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (isFav)
                                const Icon(Icons.favorite,
                                    color: Colors.red, size: 18),
                              if (isRead)
                                const Icon(Icons.check_circle,
                                    color: Colors.green, size: 18),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildChip(String label, String value) {
    final bool isSelected = value == ''
        ? !_showFavorites && _selectedCategory.isEmpty
        : value == 'Favorites'
            ? _showFavorites
            : _selectedCategory == value;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        selectedColor: Colors.deepOrange,
        backgroundColor: Colors.white,
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : Colors.brown,
        ),
        onSelected: (_) => _onChipTap(value),
      ),
    );
  }
}
