import 'package:material_ui/material_ui.dart';

class Shadows {
  const Shadows._();

  static const soft = [
    BoxShadow(color: Color(0x0F000000), blurRadius: 18, offset: Offset(0, 4)),
  ];

  static const floating = [
    BoxShadow(color: Color(0x1F000000), blurRadius: 32, offset: Offset(0, 10)),
  ];
}
