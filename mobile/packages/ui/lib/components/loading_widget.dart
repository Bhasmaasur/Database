import 'package:cupertino_ui/cupertino_ui.dart';

class VaultLoadingWidget extends StatelessWidget {
  final Color? color;
  final double size;
  final double padding;
  final Alignment alignment;
  const VaultLoadingWidget({
    this.color,
    this.size = 14,
    this.padding = 5,
    this.alignment = Alignment.center,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: RepaintBoundary(
          child: CupertinoActivityIndicator(radius: size / 2, color: color),
        ),
      ),
    );
  }
}
