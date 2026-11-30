import 'package:flutter/material.dart';

/// Live Tracking (step plan §2, §3.2): the drawing constants of the moving map, read from the design «Ærend Kunde
/// Bergen» (`data-lk-kort`, `lkRamme`, `gmBrikke`) — look, not business: every business number comes from the
/// snapshot's `config`. One place, so the design gate compares one file.
abstract final class SpLiveTokens {
  // The card (§3.2): 14 / 136, 362 × 420, radius 28.
  static const double kortB = 362, kortH = 420, kortRadius = 28;
  static const Color kortBg = Color(0xFF4A5A5E);

  // The route (§3.2): ahead 12 dp at 26 % under 5 dp solid; behind 2.4 dp at 42 %.
  static const Color glod = Color(0xFFF26D3D);
  static const Color glodHalo = Color(0x42F26D3D); // .26
  static const Color glodBak = Color(0x6BF26D3D); // .42
  static const double ruteHalo = 12, ruteForan = 5, ruteBak = 2.4;

  // Ægil (§3.2): 76 × 76 anchored 50 % / 88 %; car 86 × 56 at −5/15; on foot 62 × 62 at 7/6.
  static const double aegil = 76, aegilAnkerY = .88;
  static const Color skygge = Color(0x610A141A); // rgba(10,20,26,.38)

  // The wedge: 18 dp, 13 dp ahead, fill ull, edge rgba(10,26,34,.8) 1.4.
  static const double kile = 18, kileForan = 13;
  static const Color ull = Color(0xFFF5F3EF);
  static const Color kileKant = Color(0xCC0A1A22);

  // The box (§3.2).
  static const double boksMinB = 104;
  static const Color boksTopp = Color(0xDB0A202A); // rgba(10,32,42,.86)
  static const Color boksBunn = Color(0xED06161E); // rgba(6,22,30,.93)
  static const Color boksLinje2 = Color(0xFFBFD8DF);

  // The home pin (§3.2).
  static const Color pinLys = Color(0xFFFFFFFF), pinGra = Color(0xFFC9D8DC);
  static const Color fjord1 = Color(0xFF3A8797), fjord2 = Color(0xFF1E4F5C), fjord3 = Color(0xFF163C46);
  static const Color tak = Color(0xFFF26D3D), takKant = Color(0xFFC84A1F), vegg = Color(0xFFF5F3EF), vindu = Color(0xFFF6C94E);
  static const Color mint = Color(0xFF5CE0B8), mintLys = Color(0xFFA6F7DD), mintMork = Color(0xFF2FA886);

  // The address chip (§3.2): 9 dp w800 bark on ull, padding 2/7, radius 8.
  static const Color bark = Color(0xFF23201D);

  // Buttons (§3.2): 42 × 42, radius 15.
  static const double knapp = 42, knappRadius = 15;
  static const Color knappTopp = Color(0xC70A202A), knappBunn = Color(0xE606161E);

  // The door card (§3.2, MSA §9.2).
  static const Color doerTopp = Color(0xE60A202A), doerBunn = Color(0xF206161E);
  static const Color doerTekst = Color(0xFFDCE9EC), doerKnappTekst = Color(0xFF0F2A33);

  /// The map style (MSA §12, step plan §3.2): land, water, parks, buildings, roads, borders and names in the fjord
  /// colours; icons for places and transit off. Used inline until the cloud map id exists (P8, 🔒 §9.3).
  static const String kartStil = '''
[
  {"elementType":"geometry","stylers":[{"color":"#1e4651"}]},
  {"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#0b222a"},{"weight":3}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#dce8ea"}]},
  {"featureType":"administrative.country","elementType":"geometry.stroke","stylers":[{"color":"#6098a4"},{"lightness":-8}]},
  {"featureType":"administrative.country","elementType":"labels.text.fill","stylers":[{"color":"#d2e1e4"}]},
  {"featureType":"administrative.locality","elementType":"labels.text.fill","stylers":[{"color":"#eef4f5"}]},
  {"featureType":"administrative.neighborhood","elementType":"labels.text.fill","stylers":[{"color":"#c4d6da"}]},
  {"featureType":"administrative.land_parcel","stylers":[{"visibility":"off"}]},
  {"featureType":"landscape.man_made","elementType":"geometry.fill","stylers":[{"color":"#24505c"}]},
  {"featureType":"landscape.man_made","elementType":"geometry.stroke","stylers":[{"color":"#112e37"}]},
  {"featureType":"poi","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#1f5548"}]},
  {"featureType":"poi.park","elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","elementType":"labels.text.fill","stylers":[{"color":"#8fd0b2"}]},
  {"featureType":"road","elementType":"geometry.fill","stylers":[{"color":"#2c5e6b"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#14343e"}]},
  {"featureType":"road.arterial","elementType":"geometry.fill","stylers":[{"color":"#3a7381"}]},
  {"featureType":"road.highway","elementType":"geometry.fill","stylers":[{"color":"#3a7381"}]},
  {"featureType":"road","elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#16363f"}]},
  {"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#86b4c1"}]}
]''';
}
