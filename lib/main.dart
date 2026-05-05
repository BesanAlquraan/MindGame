import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flame/game.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/effects.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const MyApp());
}

/* ================= APP ================= */
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: const MenuScreen(),
    );
  }
}

/* ================= MENU ================= */
class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F1115),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text("Mind Flip",
                style: TextStyle(fontSize: 34, color: Colors.white)),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const GamePage()),
                );
              },
              child: const Text("Start"),
            ),
          ],
        ),
      ),
    );
  }
}

/* ================= GAME PAGE ================= */
class GamePage extends StatefulWidget {
  const GamePage({super.key});

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  late MemoryGame game;

  @override
  void initState() {
    super.initState();
    game = MemoryGame(onGameOver: (score) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => GameOver(score: score)),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return GameWidget(
      game: game,
      overlayBuilderMap: {
        'hud': (_, MemoryGame g) => HUD(game: g),
      },
      initialActiveOverlays: const ['hud'],
    );
  }
}

/* ================= GAME ================= */
class MemoryGame extends FlameGame with TapCallbacks {
  final Function(int) onGameOver;

  MemoryGame({required this.onGameOver});

  List<CardBox> cards = [];
  Set<CardBox> targets = {};

  int level = 1;
  int score = 0;
  int lives = 3;
  int streak = 0;

  bool canTap = false;
  bool freeze = false;

  double timeLeft = 10;
  double maxTime = 10;

  Color flashColor = Colors.transparent;

  /* ===== LIVE NOTIFIERS (IMPORTANT FIX) ===== */
  final ValueNotifier<int> livesNotifier = ValueNotifier(3);
  final ValueNotifier<int> scoreNotifier = ValueNotifier(0);
  final ValueNotifier<double> timeNotifier = ValueNotifier(10);

  @override
  Color backgroundColor() => const Color(0xFF111111);

  @override
  Future<void> onLoad() async {
    startLevel();
  }

  /* ================= DIFFICULTY ================= */
  int get gridSize => (level < 3)
      ? 3
      : (level < 6)
      ? 4
      : 5;

  double get levelTime => max(3, 8 - (level * 0.3));

  int get targetCount => (2 + level ~/ 2).clamp(2, 10);

  /* ================= LEVEL ================= */
  void startLevel() {
    for (final c in cards) {
      c.removeFromParent();
    }

    cards.clear();
    targets.clear();

    canTap = false;
    freeze = false;

    timeLeft = levelTime;
    maxTime = levelTime;

    /* sync UI */
    livesNotifier.value = lives;
    scoreNotifier.value = score;
    timeNotifier.value = timeLeft;

    final tile = size.x / gridSize;
    final rnd = Random();

    final gridWidth = gridSize * tile;
    final gridHeight = gridSize * tile;

    final offsetX = (size.x - gridWidth) / 2;
    final offsetY = (size.y - gridHeight) / 2;

    for (int i = 0; i < gridSize * gridSize; i++) {
      final row = i ~/ gridSize;
      final col = i % gridSize;

      final card = CardBox(
        position: Vector2(
          offsetX + col * tile,
          offsetY + row * tile,
        ),
        size: Vector2(tile - 6, tile - 6),
      );

      cards.add(card);
      add(card);
    }

    while (targets.length < targetCount) {
      targets.add(cards[rnd.nextInt(cards.length)]);
    }

    for (final c in targets) {
      c.flip(true);
    }

    Future.delayed(const Duration(seconds: 2), () {
      for (final c in cards) {
        c.flip(false);
      }
      canTap = true;
    });
  }

  /* ================= UPDATE ================= */
  @override
  void update(double dt) {
    super.update(dt);

    if (!canTap || freeze) return;

    timeLeft -= dt;
    timeNotifier.value = timeLeft;

    if (timeLeft <= 0) {
      loseLife();
    }
  }

  void loseLife() {
    lives--;
    streak = 0;

    livesNotifier.value = lives;
    flashScreen(Colors.red);

    if (lives <= 0) {
      saveScore();
      onGameOver(score);
      return;
    }

    startLevel();
  }

  /* ================= TAP ================= */
  @override
  void onTapDown(TapDownEvent event) {
    if (!canTap) return;

    final pos = event.canvasPosition;

    for (final c in cards) {
      if (c.toRect().contains(pos.toOffset())) {
        handleTap(c);
        break;
      }
    }
  }

  void handleTap(CardBox card) {
    if (card.tapped) return;

    final correct = targets.contains(card);

    card.tap(correct);

    if (correct) {
      score += 10;
      streak++;
      scoreNotifier.value = score;

      flashScreen(Colors.green);

      if (streak >= 3) {
        level++;
        streak = 0;
      }
    } else {
      lives--;
      livesNotifier.value = lives;
      streak = 0;
      flashScreen(Colors.red);
    }

    if (lives <= 0) {
      saveScore();
      onGameOver(score);
    }

    if (targets.every((c) => c.tapped && c.correct)) {
      Future.delayed(const Duration(seconds: 1), () {
        level++;
        startLevel();
      });
    }
  }

  void flashScreen(Color color) {
    flashColor = color;
    Future.delayed(const Duration(milliseconds: 200), () {
      flashColor = Colors.transparent;
    });
  }

  Future<void> saveScore() async {
    final prefs = await SharedPreferences.getInstance();
    int best = prefs.getInt('best') ?? 0;

    if (score > best) {
      await prefs.setInt('best', score);
    }
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);

    if (flashColor != Colors.transparent) {
      final paint = Paint()..color = flashColor.withOpacity(0.2);
      canvas.drawRect(size.toRect(), paint);
    }
  }
}

/* ================= CARD ================= */
class CardBox extends PositionComponent {
  bool faceUp = false;
  bool tapped = false;
  bool correct = false;

  CardBox({required Vector2 position, required Vector2 size})
      : super(position: position, size: size);

  void flip(bool show) {
    add(
      RotateEffect.to(
        show ? 3.14 : 0,
        EffectController(duration: 0.25),
        onComplete: () => faceUp = show,
      ),
    );
  }

  void tap(bool isCorrect) {
    tapped = true;
    correct = isCorrect;

    add(
      ScaleEffect.by(
        Vector2.all(1.1),
        EffectController(duration: 0.1, reverseDuration: 0.1),
      ),
    );
  }

  @override
  void render(Canvas canvas) {
    final paint = Paint();

    if (tapped && correct) {
      paint.color = Colors.greenAccent;
    } else if (tapped && !correct) {
      paint.color = Colors.redAccent;
    } else if (faceUp) {
      paint.color = Colors.amber;
    } else {
      paint.color = Colors.blueGrey.shade800;
    }

    final rect = RRect.fromRectAndRadius(
      size.toRect(),
      const Radius.circular(14),
    );

    final shadow = Paint()
      ..color = Colors.black.withOpacity(0.4)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

    canvas.drawRRect(rect.shift(const Offset(3, 3)), shadow);
    canvas.drawRRect(rect, paint);
  }
}

/* ================= HUD ================= */
class HUD extends StatelessWidget {
  final MemoryGame game;

  const HUD({super.key, required this.game});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 40,
      left: 20,
      right: 20,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.35),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.white.withOpacity(0.1),
          ),
        ),
        child: Column(
          children: [
            /* ================= TOP ROW ================= */
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                /* ❤️ LIVES */
                ValueListenableBuilder<int>(
                  valueListenable: game.livesNotifier,
                  builder: (_, lives, __) {
                    return Row(
                      children: [
                        const Icon(Icons.favorite, color: Colors.red, size: 18),
                        const SizedBox(width: 6),
                        Text(
                          "$lives",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    );
                  },
                ),

                /* ⭐ SCORE */
                ValueListenableBuilder<int>(
                  valueListenable: game.scoreNotifier,
                  builder: (_, score, __) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        "⭐ $score",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    );
                  },
                ),

                /* 🔥 LEVEL */

              ],
            ),

            const SizedBox(height: 10),

            /* ================= PROGRESS BAR ================= */
            ValueListenableBuilder<double>(
              valueListenable: game.timeNotifier,
              builder: (_, time, __) {
                double progress = time / game.maxTime;

                return ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    height: 12,
                    decoration: BoxDecoration(
                      color: Colors.white12,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Stack(
                      children: [
                        FractionallySizedBox(
                          widthFactor: progress.clamp(0.0, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [
                                  Colors.orange,
                                  Colors.deepOrange,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
/* ================= GAME OVER ================= */
class GameOver extends StatelessWidget {
  final int score;

  const GameOver({super.key, required this.score});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text("Game Over",
                style: TextStyle(color: Colors.white, fontSize: 28)),
            Text("Score: $score",
                style: const TextStyle(color: Colors.orange, fontSize: 24)),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const MenuScreen()),
                );
              },
              child: const Text("Back"),
            ),
          ],
        ),
      ),
    );
  }
}