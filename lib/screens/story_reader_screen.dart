import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/stories_repository.dart';
import '../data/story_item.dart';
import 'home_screen.dart';

/// Screen that displays a single story for comfortable reading.
///
/// Supports swiping between stories, adjusting font size, marking favorites,
/// and sharing. When [isAlibiMode] is true, the screen opens on a random
/// mid-book story and marks it as read.
class StoryReaderScreen extends StatefulWidget {
  const StoryReaderScreen({
    super.key,
    this.initialIndex = 0,
    this.isAlibiMode = false,
  });

  final int initialIndex;
  final bool isAlibiMode;

  @override
  State<StoryReaderScreen> createState() => _StoryReaderScreenState();
}

class _StoryReaderScreenState extends State<StoryReaderScreen>
    with WidgetsBindingObserver {
  static const MethodChannel _channel =
      MethodChannel('com.desi.parivarik_kahaniyan/system_guard');

  final StoriesRepository _repo = StoriesRepository.instance;

  late final PageController _pageController;
  late int _currentIndex;

  double _fontSize = 18.0;
  Set<int> _favoriteIds = <int>{};
  Set<int> _readIds = <int>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    if (widget.isAlibiMode) {
      final int midIndex = 15 + (DateTime.now().millisecondsSinceEpoch % 71);
      _currentIndex = midIndex.clamp(15, 85);
    } else {
      _currentIndex = widget.initialIndex.clamp(0, _repo.allStories.length - 1);
    }

    _pageController = PageController(initialPage: _currentIndex);
    _initData();

    // Secure flag handling if the app is already resumed.
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _scheduleClearSecureFlag();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _scheduleClearSecureFlag();
    }
  }

  Future<void> _scheduleClearSecureFlag() async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    try {
      await _channel.invokeMethod<void>('setSecureFlag', false);
    } catch (_) {
      // MethodChannel may not be implemented on all platforms; ignore.
    }
  }

  Future<void> _initData() async {
    _favoriteIds = await _repo.loadFavorites();
    _readIds = await _repo.loadReadStories();

    final StoryItem story = _repo.allStories[_currentIndex];
    if (!_readIds.contains(story.id)) {
      _readIds.add(story.id);
      await _repo.saveReadStories(_readIds);
    }

    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _toggleFavorite(StoryItem story) async {
    setState(() {
      if (_favoriteIds.contains(story.id)) {
        _favoriteIds.remove(story.id);
      } else {
        _favoriteIds.add(story.id);
      }
    });
    await _repo.saveFavorites(_favoriteIds);
  }

  Future<void> _copyStory(StoryItem story) async {
    await Clipboard.setData(
      ClipboardData(text: '${story.title}\n\n${story.text}'),
    );
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return const AlertDialog(
          title: Text('Done'),
          content: Text('Kahani copy ho gayi.'),
        );
      },
    );
  }

  void _goToPrevious() {
    if (_currentIndex > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _goToNext() {
    if (_currentIndex < _repo.allStories.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _handleBack() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (BuildContext context) => const HomeScreen(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final StoryItem story = _repo.allStories[_currentIndex];
    final bool isFav = _favoriteIds.contains(story.id);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) {
          _handleBack();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFFFF8E1),
        appBar: AppBar(
          backgroundColor: Colors.deepOrange,
          title: Text(
            widget.isAlibiMode
                ? 'Reading #${story.id} of ${_repo.allStories.length}'
                : 'Kahani #${story.id} / ${_repo.allStories.length}',
          ),
          actions: [
            IconButton(
              icon: Icon(
                isFav ? Icons.favorite : Icons.favorite_border,
                color: isFav ? Colors.red : Colors.white,
              ),
              onPressed: () => _toggleFavorite(story),
            ),
            IconButton(
              icon: const Icon(Icons.copy),
              onPressed: () => _copyStory(story),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _repo.allStories.length,
                onPageChanged: (int index) {
                  setState(() {
                    _currentIndex = index;
                  });
                  final StoryItem s = _repo.allStories[index];
                  if (!_readIds.contains(s.id)) {
                    _readIds.add(s.id);
                    _repo.saveReadStories(_readIds);
                  }
                },
                itemBuilder: (BuildContext context, int index) {
                  final StoryItem s = _repo.allStories[index];
                  return _buildStoryCard(s);
                },
              ),
            ),
            _buildBottomBar(story),
          ],
        ),
      ),
    );
  }

  Widget _buildStoryCard(StoryItem story) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Card(
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.deepOrange[50],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  story.category,
                  style: const TextStyle(
                    color: Colors.deepOrange,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                story.title,
                style: TextStyle(
                  fontSize: _fontSize + 6,
                  fontWeight: FontWeight.bold,
                  color: Colors.brown[800],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                story.text,
                style: TextStyle(
                  fontSize: _fontSize,
                  height: 1.6,
                  color: Colors.brown[900],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar(StoryItem story) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 4,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.remove),
            tooltip: 'Chhota font',
            onPressed: () {
              setState(() {
                _fontSize = (_fontSize - 2).clamp(12.0, 32.0);
              });
            },
          ),
          Text(
            'A',
            style: TextStyle(
              fontSize: _fontSize * 0.7,
              fontWeight: FontWeight.bold,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Bada font',
            onPressed: () {
              setState(() {
                _fontSize = (_fontSize + 2).clamp(12.0, 32.0);
              });
            },
          ),
          const Spacer(),
          ElevatedButton.icon(
            onPressed: _currentIndex > 0 ? _goToPrevious : null,
            icon: const Icon(Icons.arrow_back),
            label: const Text('Pichhli'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepOrange,
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed:
                _currentIndex < _repo.allStories.length - 1 ? _goToNext : null,
            icon: const Icon(Icons.arrow_forward),
            label: const Text('Agli'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepOrange,
            ),
          ),
        ],
      ),
    );
  }
}
