import 'package:flutter/material.dart';
import 'package:mobile/app/theme/brand_colors.dart';

// Every adjustable value of the role picker, in one place: the tile itself
// and the "Wybierz profil" screen. Sizes are Flutter logical pixels (the same physical
// size on every phone) or fractions of a tile's side where noted.

/// The tile itself.
abstract final class ChoiceTileStyle {
  /// Corner radius as a fraction of the side.
  static const cornerRadius = 0.0;

  /// The letter in the square: height as a fraction of the side, and weight.
  static const letterSize = 0.5;
  static const letterWeight = FontWeight.w600;

  /// Text size of the name and of the role as a fraction of the side.
  static const nameSize = 0.14;
  static const roleSize = 0.11;
  static const nameWeight = FontWeight.w500;

  /// A name too long for the tile's width gets smaller, down to this
  /// fraction of its normal size; only then it is cut with "…".
  static const nameMinScale = 0.7;

  /// Gap between the square and the name, as a fraction of the side.
  static const labelGap = 0.06;

  /// Colours of client tiles, used in turn in the order of the account's
  /// profiles; the trainer tile always gets [trainerColor].
  static const clientColors = [
    BrandColors.teal300,
    BrandColors.teal100,
    BrandColors.teal500,
  ];
  static const trainerColor = BrandColors.teal700;

  /// Letter colours: dark on light squares, white on dark ones.
  static const darkLetterColor = Color.fromARGB(255, 20, 60, 71);
  static const lightLetterColor = Colors.white;
}

/// The "Wybierz profil" screen.
abstract final class RolePickerStyle {
  /// Tiles in one row. The tile size follows from the row width divided by
  /// this number; extra tiles go to new rows and the screen scrolls.
  static const tilesPerRow = 2;

  /// The row is never wider than this, so tiles keep the same size on every
  /// phone.
  static const maxRowWidth = 280.0;

  /// Gap between tiles, horizontally and vertically.
  static const tileSpacing = 24.0;

  /// Background of the screen; `null` is the same as the rest of the app
  /// (from the theme).
  static const Color? backgroundColor = null;

  /// Space between the screen edges and the content, and below the last
  /// row of tiles.
  static const sideMargin = 24.0;
  static const bottomMargin = 24.0;

  /// The title is pinned to the top of the screen: its colour and weight,
  /// the space above it (below the status bar) and between it and the tiles.
  static const titleColor = BrandColors.teal900;
  static const titleWeight = FontWeight.w600;
  static const titleTopMargin = 24.0;
  static const titleBottomMargin = 28.0;

  /// "Powrót do logowania" / "Powrót do profilu" is pinned to the bottom of
  /// the screen, this far above its edge.
  static const backBottomMargin = 24.0;
}
