import 'package:flutter/painting.dart';

// The shapes of the values in `client_theme_config.dart`. Change the values
// there; change this file only to add a new kind of value.

/// Colours of one brightness (light or dark) of the client app.
class ClientPalette {
  const ClientPalette({
    required this.background,
    required this.ink,
    required this.muted,
    required this.faint,
    required this.line,
    required this.surface,
    required this.primary,
    required this.onPrimary,
    required this.primarySoft,
    required this.accent,
    required this.highlight,
    required this.orange,
    required this.orangeText,
    required this.orangeTintOpacity,
    required this.ok,
    required this.scheduled,
    required this.todayFill,
    required this.scrim,
    required this.onBadge,
    required this.ownMarker,
    required this.freeEntry,
    required this.chatAvatars,
    required this.onChatAvatar,
    required this.switchKnobOn,
    required this.classFallback,
    required this.groupMarker,
    required this.personalMarker,
    required this.consultationMarker,
    required this.profileBanner,
    required this.onProfileBanner,
    required this.photoViewer,
    required this.onPhotoViewer,
    required this.photoMoreScrim,
    required this.removeBadge,
    required this.onRemoveBadge,
    required this.blockedOpacity,
    required this.availabilityBar,
    required this.timeOffHatch,
  });

  /// Page, sheet and navigation bar background.
  final Color background;

  /// Text, icons, secondary button frame and label.
  final Color ink;

  /// Secondary text, inactive tabs and navigation items.
  final Color muted;

  /// Past days, grab handle, used entries, disabled controls.
  final Color faint;

  /// Every divider and outline.
  final Color line;

  /// Quiet filled areas (waiting-list box, avatar placeholder).
  final Color surface;

  /// Primary button, next-class bar, switch on.
  final Color primary;

  /// Text and icons on [primary].
  final Color onPrimary;

  /// Selected row in a picker sheet, event chat avatar.
  final Color primarySoft;

  /// Selected bottom navigation icon and label.
  final Color accent;

  /// Hints such as "right after your class".
  final Color highlight;

  /// Today, changes, badges, ending pass.
  final Color orange;

  /// Text inside orange-tinted strips.
  final Color orangeText;

  /// Opacity of [orange] behind make-up and offer strips.
  final double orangeTintOpacity;

  /// "Active" status.
  final Color ok;

  /// "Scheduled" status.
  final Color scheduled;

  /// Today's cell in the month grid.
  final Color todayFill;

  /// Behind bottom sheets.
  final Color scrim;

  /// Number inside a badge.
  final Color onBadge;

  /// Marker of an own class under a calendar day.
  final Color ownMarker;

  /// Remaining entries on the pass bar.
  final Color freeEntry;

  /// Backgrounds of private chat avatars, picked by the person's name.
  final List<Color> chatAvatars;

  /// Initials on a private chat avatar.
  final Color onChatAvatar;

  /// Knob of a switch that is on.
  final Color switchKnobOn;

  /// Class colour when the service type has none.
  final Color classFallback;

  /// The square of a group class, a personal training and a consultation in
  /// the trainer's Grafik.
  final Color groupMarker;
  final Color personalMarker;
  final Color consultationMarker;

  /// The band behind the large initials on the profile tab; it fades out to
  /// the left.
  final Color profileBanner;

  /// The initials on [profileBanner].
  final Color onProfileBanner;

  /// Background of a photo shown full screen, the same in both themes.
  final Color photoViewer;

  /// Icons and text over [photoViewer].
  final Color onPhotoViewer;

  /// Darkens the last photo tile of a message under its "+N".
  final Color photoMoreScrim;

  /// The small square with an X that takes a picked file out.
  final Color removeBadge;

  /// The X on [removeBadge].
  final Color onRemoveBadge;

  /// Opacity of controls the phone overrides, e.g. the phone column of the
  /// notification settings while the phone blocks notifications.
  final double blockedOpacity;

  /// The trainer's own working hours in the availability week: full for
  /// every week, hatched for one week only.
  final Color availabilityBar;

  /// The hatching of approved time off over the availability week.
  final Color timeOffHatch;

  Color get orangeTint => orange.withValues(alpha: orangeTintOpacity);
}

/// One text style: size in logical pixels, weight, letter spacing in em and
/// line height as a multiple of the size.
class ClientTextSpec {
  const ClientTextSpec(
    this.size, {
    this.weight = FontWeight.w400,
    this.letterSpacingEm = 0,
    this.height = 1.3,
    this.upperCase = false,
  });

  final double size;
  final FontWeight weight;
  final double letterSpacingEm;
  final double height;

  /// Whether text in this style is written in capitals (section labels).
  final bool upperCase;
}

/// Every text style of the client app.
class ClientTypography {
  const ClientTypography({
    required this.fontFamily,
    required this.selectedWeight,
    this.fontScale = 1,
    required this.pageTitle,
    required this.sheetTitle,
    required this.sheetTitleSmall,
    required this.hero,
    required this.heroUnit,
    required this.weekDaySelected,
    required this.weekDay,
    required this.stripDay,
    required this.monthTitle,
    required this.monthLabel,
    required this.nextClass,
    required this.when,
    required this.eventTitle,
    required this.eventTime,
    required this.rowTitle,
    required this.pickerTitle,
    required this.consequenceTitle,
    required this.changeLine,
    required this.body,
    required this.tab,
    required this.segment,
    required this.button,
    required this.buttonLarge,
    required this.buttonGhost,
    required this.meta,
    required this.warning,
    required this.strip,
    required this.rowValue,
    required this.caption,
    required this.lineValue,
    required this.lineLabel,
    required this.label,
    required this.status,
    required this.navLabel,
    required this.badge,
    required this.bigNumber,
    required this.placesNumber,
    required this.statNumber,
    required this.historyDate,
    required this.kicker,
    required this.entryChange,
    required this.offerPrice,
    required this.checkoutPrice,
    required this.profileMonogram,
    required this.profileName,
    required this.traineeName,
    required this.avatarInitials,
    required this.field,
    required this.fieldLabel,
    required this.fieldLabelFloating,
    required this.loginTitle,
    required this.loginIntro,
    required this.fieldLabelAbove,
    required this.link,
    required this.chatTitle,
    required this.chatInfoName,
    required this.settingTitle,
  });

  final String fontFamily;

  /// Weight of the selected tab, segment and navigation label.
  final FontWeight selectedWeight;

  /// Multiplies the size of every text style below, to make all client text
  /// bigger or smaller at once.
  final double fontScale;

  /// Tab header ("Zajęcia", "Karnety").
  final ClientTextSpec pageTitle;

  /// Class sheet title.
  final ClientTextSpec sheetTitle;

  /// Picker, make-up and confirmation sheet titles.
  final ClientTextSpec sheetTitleSmall;

  /// Remaining entries on a pass.
  final ClientTextSpec hero;

  /// "z 8 wejść" next to [hero].
  final ClientTextSpec heroUnit;

  /// Selected day in the week strip.
  final ClientTextSpec weekDaySelected;

  /// Days in the month grid.
  final ClientTextSpec weekDay;

  /// Other days in the week strip.
  final ClientTextSpec stripDay;

  /// Month name above the month grid.
  final ClientTextSpec monthTitle;

  /// Month name above the week strip; it grows into [monthTitle] as the
  /// month opens.
  final ClientTextSpec monthLabel;

  /// Next-class bar title and the pass picker name.
  final ClientTextSpec nextClass;

  /// Date and time under a sheet title.
  final ClientTextSpec when;

  /// Class name in the day list.
  final ClientTextSpec eventTitle;

  /// Start time in the day list.
  final ClientTextSpec eventTime;

  /// List row title.
  final ClientTextSpec rowTitle;

  /// Row title in a picker or make-up sheet.
  final ClientTextSpec pickerTitle;

  /// Title of a cancellation consequence.
  final ClientTextSpec consequenceTitle;

  /// Orange change line under a class title in the day list.
  final ClientTextSpec changeLine;

  /// Default text.
  final ClientTextSpec body;

  /// Full-width tabs ("Moje karnety | Kup karnet").
  final ClientTextSpec tab;

  /// Segmented switch ("Moje | Wszystkie").
  final ClientTextSpec segment;

  /// Secondary and small buttons.
  final ClientTextSpec button;

  /// Primary button in a sheet.
  final ClientTextSpec buttonLarge;

  /// Frameless low-priority button and strip action.
  final ClientTextSpec buttonGhost;

  /// Row subtitles, warnings, strips.
  final ClientTextSpec meta;

  /// Plain warning text in a sheet (cancellation rules).
  final ClientTextSpec warning;

  /// Text of tinted strips and hints.
  final ClientTextSpec strip;

  /// Value on the right of a list row.
  final ClientTextSpec rowValue;

  /// Key-value labels, sheet kicker, day headers.
  final ClientTextSpec caption;

  /// Value of a sheet line.
  final ClientTextSpec lineValue;

  /// Label above a sheet line value.
  final ClientTextSpec lineLabel;

  /// Section labels in capitals.
  final ClientTextSpec label;

  /// Pass status next to its dot.
  final ClientTextSpec status;

  /// Bottom navigation labels.
  final ClientTextSpec navLabel;

  /// Number inside a badge.
  final ClientTextSpec badge;

  /// Large numbers (waiting-list position, history summary).
  final ClientTextSpec bigNumber;

  /// Free places in a class sheet and the day list.
  final ClientTextSpec placesNumber;

  /// Numbers of the history summary ("5 obecności").
  final ClientTextSpec statNumber;

  /// Day and month in a history row ("21.11").
  final ClientTextSpec historyDate;

  /// The small line above a notification's title ("Zmiana zajęć").
  final ClientTextSpec kicker;

  /// Change of the entry balance in an entry history row ("−1", "+8").
  final ClientTextSpec entryChange;

  /// Price of a variant in the pass offer.
  final ClientTextSpec offerPrice;

  /// Price on the checkout screen.
  final ClientTextSpec checkoutPrice;

  /// Large initials on the profile tab.
  final ClientTextSpec profileMonogram;

  /// Name on the profile tab.
  final ClientTextSpec profileName;

  /// A trainee's name in one line above the tabs of their overview.
  final ClientTextSpec traineeName;

  /// Initials in the large profile avatar.
  final ClientTextSpec avatarInitials;

  /// Text typed into a form field.
  final ClientTextSpec field;

  /// Label inside an empty form field.
  final ClientTextSpec fieldLabel;

  /// Label of a filled form field, on its top edge. Material draws it at
  /// 75 % of this size.
  final ClientTextSpec fieldLabelFloating;

  /// Big title of the sign-in screens ("Zaloguj się").
  final ClientTextSpec loginTitle;

  /// Intro under a sign-in title.
  final ClientTextSpec loginIntro;

  /// Label above a form field on the sign-in screens.
  final ClientTextSpec fieldLabelAbove;

  /// Underlined text link under a primary button.
  final ClientTextSpec link;

  /// The name in a conversation's header.
  final ClientTextSpec chatTitle;

  /// The name in a conversation's details.
  final ClientTextSpec chatInfoName;

  /// The title of a settings row with switches (notification settings).
  final ClientTextSpec settingTitle;
}

/// Lines, corners and outlines.
class ClientShape {
  const ClientShape({
    required this.radius,
    required this.hairline,
    required this.tabIndicator,
    required this.selectedDayUnderline,
    required this.monthSelectedUnderline,
    required this.focusOutline,
    required this.entryOutline,
    required this.checkboxBorder,
    required this.bubbleRadius,
  });

  /// Corner radius of every box. The style has sharp corners: 0.
  final double radius;

  /// Width of dividers, outlines and button frames.
  final double hairline;

  /// Underline of the selected tab.
  final double tabIndicator;

  /// Orange underline under the selected day in the week strip.
  final double selectedDayUnderline;

  /// Ink underline under the selected day in the month grid.
  final double monthSelectedUnderline;

  /// Frame of a focused text field or a selected option.
  final double focusOutline;

  /// Frame of a reserved-entry tile in the entry history.
  final double entryOutline;

  /// Frame of a checkbox.
  final double checkboxBorder;

  /// Corners of a chat message bubble, the one rounded element.
  final double bubbleRadius;
}

/// Gaps and paddings.
class ClientSpacing {
  const ClientSpacing({
    required this.page,
    required this.sheet,
    required this.sheetBottom,
    required this.rowVertical,
    required this.section,
    required this.xxs,
    required this.xs,
    required this.s,
    required this.m,
    required this.l,
    required this.xl,
  });

  /// Left and right padding of a screen.
  final double page;

  /// Left and right padding of a bottom sheet.
  final double sheet;

  /// Padding under the last item of a bottom sheet.
  final double sheetBottom;

  /// Top and bottom padding of a list row.
  final double rowVertical;

  /// Gap between a strip or picker and the content below it.
  final double section;

  /// The scale of gaps, from the smallest.
  final double xxs;
  final double xs;
  final double s;
  final double m;
  final double l;
  final double xl;
}

/// Sizes of components.
class ClientSizes {
  const ClientSizes({
    required this.buttonHeight,
    required this.buttonSmallHeight,
    required this.buttonPrimaryHeight,
    required this.buttonPairWidth,
    required this.buttonPadding,
    required this.buttonSmallPadding,
    required this.buttonGhostHeight,
    required this.iconButton,
    required this.tapTarget,
    required this.settingsRow,
    required this.icon,
    required this.headerHeight,
    required this.navBarHeight,
    required this.navIcon,
    required this.badge,
    required this.segmentHeight,
    required this.grabWidth,
    required this.grabHeight,
    required this.statusDot,
    required this.unreadDot,
    required this.classSquare,
    required this.timeColumn,
    required this.keyColumn,
    required this.switchWidth,
    required this.switchHeight,
    required this.switchKnob,
    required this.entryBarHeight,
    required this.entryBarGap,
    required this.ownMarkerWidth,
    required this.ownMarkerHeight,
    required this.changeDot,
    required this.newEntryBar,
    required this.avatar,
    required this.avatarSmall,
    required this.consequenceIcon,
    required this.consequenceGlyph,
    required this.profileAvatar,
    required this.textFieldMinHeight,
    required this.weekStripHeight,
    required this.monthRowHeight,
    required this.entryTileWidth,
    required this.entryTileHeight,
    required this.entryBarMaxSegments,
    required this.checkbox,
    required this.checkboxGlyph,
    required this.offerBuyWidth,
    required this.profileBanner,
    required this.fieldPaddingVertical,
    required this.emptyIcon,
    required this.fieldHeight,
    required this.loginTopBar,
    required this.loginGutter,
    required this.loginFirstFieldGap,
    required this.loginFieldGap,
    required this.loginButtonGap,
    required this.loginLinkGap,
    required this.loginFooterBottom,
    required this.attachmentThumb,
    required this.attachmentRemove,
    required this.attachmentRemoveGlyph,
    required this.attachmentChipWidth,
    required this.messagePhotoGap,
    required this.messagePhotoMax,
    required this.mediaGridGap,
    required this.mediaGridColumns,
    required this.fileIcon,
    required this.progressLine,
    required this.chatHeaderAvatar,
    required this.settingSwitchColumn,
    required this.attendanceToggle,
    required this.attendanceGlyph,
  });

  /// Secondary button standing alone.
  final double buttonHeight;

  /// Secondary button in a pair or inside a card.
  final double buttonSmallHeight;

  /// Primary button in a sheet.
  final double buttonPrimaryHeight;

  /// Width of each button of a centred pair.
  final double buttonPairWidth;

  /// Horizontal padding inside a button.
  final double buttonPadding;

  /// Horizontal padding inside a small button.
  final double buttonSmallPadding;

  /// Frameless button.
  final double buttonGhostHeight;

  /// Tap box of an icon button (bell, history, filter).
  final double iconButton;

  /// Minimum touch target of any tappable element.
  final double tapTarget;

  /// Minimum height of an option row on the profile tab, easy to hit.
  final double settingsRow;

  /// Default icon size.
  final double icon;

  /// Height of a tab header with its title.
  final double headerHeight;

  /// Height of the bottom navigation, without the system inset.
  final double navBarHeight;

  final double navIcon;

  /// Minimum width and height of a count badge.
  final double badge;

  final double segmentHeight;
  final double grabWidth;
  final double grabHeight;

  /// Round dot before a pass status.
  final double statusDot;

  /// Square after an unread row title.
  final double unreadDot;

  /// Class colour square on the day list axis.
  final double classSquare;

  /// Width of the time column in the day list.
  final double timeColumn;

  /// Width of the label column in a key-value list.
  final double keyColumn;

  final double switchWidth;
  final double switchHeight;
  final double switchKnob;

  /// Height of the pass entry bar segments, and the gap between them.
  final double entryBarHeight;
  final double entryBarGap;

  /// Marker of an own class under a calendar day.
  final double ownMarkerWidth;
  final double ownMarkerHeight;

  /// Dot of a change under a calendar day.
  final double changeDot;

  /// The orange bar on the left of a change the trainer has not seen yet
  /// (Historia zmian).
  final double newEntryBar;

  /// Chat and person avatars.
  final double avatar;
  final double avatarSmall;

  /// Framed icon in the cancellation consequences.
  final double consequenceIcon;

  /// Icon inside [consequenceIcon].
  final double consequenceGlyph;

  /// Large initials square on the profile tab.
  final double profileAvatar;

  final double textFieldMinHeight;

  /// Height of the collapsed week strip.
  final double weekStripHeight;

  /// Height of one row of the month grid.
  final double monthRowHeight;

  /// Tile that marks the kind of an entry history row.
  final double entryTileWidth;
  final double entryTileHeight;

  /// A pass with more entries shows no segmented bar.
  final int entryBarMaxSegments;

  /// Side of a checkbox and of its tick.
  final double checkbox;
  final double checkboxGlyph;

  /// Width of the "Kup" button and of its empty slot in the pass offer.
  final double offerBuyWidth;

  /// Width and minimum height of the initials band on the profile tab.
  final double profileBanner;

  /// Space above and below the text of a form field.
  final double fieldPaddingVertical;

  /// Icon above the note of an empty list.
  final double emptyIcon;

  /// Height of a form field box on the sign-in screens.
  final double fieldHeight;

  /// Bar above a sign-in screen, with the back arrow or connection test.
  final double loginTopBar;

  /// Side padding of a sign-in screen.
  final double loginGutter;

  /// Space above the first field, between fields, above the main button and
  /// between the button and the link under it.
  final double loginFirstFieldGap;
  final double loginFieldGap;
  final double loginButtonGap;
  final double loginLinkGap;

  /// Space under the footer note of the sign-in screen.
  final double loginFooterBottom;

  /// A picked photo's thumbnail above the chat input, and the height of a
  /// picked file's chip.
  final double attachmentThumb;

  /// The square with an X in the corner of a picked file, and its X.
  final double attachmentRemove;
  final double attachmentRemoveGlyph;

  /// Width of a picked file's chip above the chat input.
  final double attachmentChipWidth;

  /// Gap between the photo tiles of a message.
  final double messagePhotoGap;

  /// Photo tiles a message shows; more show as "+N" on the last one.
  final int messagePhotoMax;

  /// Gap between the tiles of a conversation's photos.
  final double mediaGridGap;

  /// Columns of a conversation's photos.
  final int mediaGridColumns;

  /// The square file icon of an attachment.
  final double fileIcon;

  /// The line that shows how much of the attachments is sent.
  final double progressLine;

  /// The avatar in a conversation's header.
  final double chatHeaderAvatar;

  /// Width of one column of switches in the notification settings.
  final double settingSwitchColumn;

  /// A square present / absent toggle on a participant row (trainer).
  final double attendanceToggle;

  /// The tick or cross inside an attendance toggle.
  final double attendanceGlyph;
}

/// The date, time and duration pickers.
class ClientPickers {
  const ClientPickers({
    required this.wheelRowHeight,
    required this.wheelVisibleRows,
    required this.wheelWidth,
    required this.wheelDiameterRatio,
    required this.wheelBandLines,
    required this.minuteStep,
    required this.durationStep,
    required this.durationMin,
    required this.durationMax,
  });

  /// Height of one row of the hour and minute wheels.
  final double wheelRowHeight;

  /// Rows of a wheel in view, the selected one in the middle.
  final int wheelVisibleRows;

  /// Width of each wheel.
  final double wheelWidth;

  /// How curved the wheels look; larger is flatter.
  final double wheelDiameterRatio;

  /// Whether the band behind the selected row has hairlines above and below
  /// its [ClientPalette.surface] fill.
  final bool wheelBandLines;

  /// Minutes between two rows of the minute wheel.
  final int minuteStep;

  /// Minutes added or taken by the duration stepper's buttons, and its
  /// shortest and longest duration.
  final int durationStep;
  final int durationMin;
  final int durationMax;
}

/// The trainer's availability week: the hour grid, its bars and the hatching
/// of hours that apply one week only and of time off.
class ClientAvailability {
  const ClientAvailability({
    required this.firstHour,
    required this.lastHour,
    required this.hourStep,
    required this.axisWidth,
    required this.edgePadding,
    required this.minRowHeight,
    required this.barWidth,
    required this.barTapWidth,
    required this.barMinHeight,
    required this.barOutline,
    required this.gridDash,
    required this.gridGap,
    required this.hatchStroke,
    required this.hatchGap,
    required this.pendingOpacity,
    required this.timeOffOpacity,
    required this.timeOffMinHeight,
    required this.timeOffInset,
    required this.dimOpacity,
    required this.pastOpacity,
    required this.tipWidth,
    required this.actionGap,
    required this.swatchWidth,
    required this.swatchHeight,
    required this.weekdayToggle,
    required this.minWeekHeight,
  });

  /// The hours the grid always shows, every [hourStep] hours; it widens to
  /// fit earlier or later hours.
  final int firstHour;
  final int lastHour;
  final int hourStep;

  /// Width of the hour labels on the left.
  final double axisWidth;

  /// Space above the first and below the last hour line.
  final double edgePadding;

  /// Shortest gap between two hour lines; the grid scrolls below it.
  final double minRowHeight;

  /// Width of a bar of hours, and of the area that reacts to a tap on it.
  final double barWidth;
  final double barTapWidth;

  /// Shortest bar, so a short stretch of hours can still be tapped.
  final double barMinHeight;

  /// Outline of a hatched bar and of the selected bar.
  final double barOutline;

  /// Dashes of the hour lines.
  final double gridDash;
  final double gridGap;

  /// Width of a hatch line and the gap between two of them.
  final double hatchStroke;
  final double hatchGap;

  /// Opacity of the orange hatching of time off that waits for a decision.
  final double pendingOpacity;

  /// Opacity of the [ClientPalette.timeOffHatch] hatching of time off.
  final double timeOffOpacity;

  /// Shortest block of time off.
  final double timeOffMinHeight;

  /// Space between a block of time off and the edges of its day column.
  final double timeOffInset;

  /// Opacity of the other days while a bar is selected.
  final double dimOpacity;

  /// Opacity of past entries in "Moje urlopy".
  final double pastOpacity;

  /// Width of the hours shown above a selected bar.
  final double tipWidth;

  /// Gap between a selected bar and its edit and delete buttons.
  final double actionGap;

  /// A legend swatch.
  final double swatchWidth;
  final double swatchHeight;

  /// A weekday toggle of the hours form.
  final double weekdayToggle;

  /// Below this height (a small phone with large text) the week, its
  /// navigation and the legend scroll together.
  final double minWeekHeight;
}

/// Durations of animations.
class ClientMotion {
  const ClientMotion({required this.short, required this.medium});

  /// Small state changes (switches, tabs).
  final Duration short;

  /// Sheets, the week strip expanding into the month.
  final Duration medium;
}

/// Everything that makes up the client theme.
class ClientThemeConfig {
  const ClientThemeConfig({
    required this.light,
    required this.dark,
    required this.typography,
    required this.shape,
    required this.spacing,
    required this.sizes,
    required this.pickers,
    required this.availability,
    required this.motion,
  });

  final ClientPalette light;
  final ClientPalette dark;
  final ClientTypography typography;
  final ClientShape shape;
  final ClientSpacing spacing;
  final ClientSizes sizes;
  final ClientPickers pickers;
  final ClientAvailability availability;
  final ClientMotion motion;
}
