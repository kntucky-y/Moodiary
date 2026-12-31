import 'package:flutter/widgets.dart';

class GoogleButton extends StatelessWidget {
  const GoogleButton({super.key, required this.width, required this.onToken});

  final double width;
  final ValueChanged<String> onToken;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
