import 'package:flutter/material.dart';

/// A retro/console family shown in the Game library and discovery hub.
class GamePlatform {
  const GamePlatform(this.name, this.icon, this.color, this.subtitle);

  final String name;
  final IconData icon;
  final Color color;
  final String subtitle;
}

const List<GamePlatform> gamePlatforms = [
  GamePlatform('Tous', Icons.games_rounded, Colors.blueGrey, 'Toutes les plateformes'),
  GamePlatform('PSP', Icons.videogame_asset_rounded, Colors.indigo, 'PlayStation Portable'),
  GamePlatform('PS2', Icons.videogame_asset_rounded, Colors.blue, 'PlayStation 2'),
  GamePlatform('PS1', Icons.videogame_asset_rounded, Colors.deepPurple, 'PlayStation'),
  GamePlatform('GBA', Icons.sports_esports_rounded, Colors.green, 'Game Boy Advance'),
  GamePlatform('SNES', Icons.sports_esports_rounded, Colors.purple, 'Super Nintendo'),
  GamePlatform('N64', Icons.sports_esports_rounded, Colors.red, 'Nintendo 64'),
  GamePlatform('NDS', Icons.sports_esports_rounded, Colors.orange, 'Nintendo DS'),
  GamePlatform('Android', Icons.android_rounded, Colors.teal, 'Android'),
  GamePlatform('PC', Icons.computer_rounded, Colors.cyan, 'Ordinateur'),
];
