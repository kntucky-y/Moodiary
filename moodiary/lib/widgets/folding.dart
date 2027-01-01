import 'package:flutter/material.dart';

import 'motion.dart';

/// A column whose removed items fold away, and whose restored ones unfold.
/// Every child needs its own key.
class Folding extends StatefulWidget {
  const Folding({super.key, required this.children});

  final List<Widget> children;

  @override
  State<Folding> createState() => _FoldingState();
}

class _Fold {
  _Fold(this.child, this.controller);

  Widget child;
  final AnimationController controller;
  bool leaving = false;
}

class _FoldingState extends State<Folding> with TickerProviderStateMixin {
  /// More changes than this are a new list, not an item that came or went.
  static const _most = 3;

  late List<_Fold> _folds = [
    for (final child in widget.children) _fold(child, 1),
  ];

  _Fold _fold(Widget child, double open) {
    assert(child.key != null, 'Folding needs a key on every child');
    return _Fold(
      child,
      AnimationController(
        vsync: this,
        value: open,
        duration: const Duration(milliseconds: 250),
      ),
    );
  }

  @override
  void didUpdateWidget(Folding old) {
    super.didUpdateWidget(old);
    final before = {for (final fold in _folds) fold.child.key: fold};
    final now = {for (final child in widget.children) child.key};
    final came = now.where(
      (key) => !before.containsKey(key) || before[key]!.leaving,
    );
    final went = _folds.where(
      (fold) => !fold.leaving && !now.contains(fold.child.key),
    );
    final still = reduceMotion(context) || came.length + went.length > _most;

    final next = <_Fold>[];
    for (final child in widget.children) {
      final known = before[child.key];
      final fold = known ?? _fold(child, still ? 1 : 0);
      fold
        ..child = child
        ..leaving = false;
      still ? fold.controller.value = 1 : fold.controller.forward();
      next.add(fold);
    }
    for (final (index, fold) in _folds.indexed) {
      if (now.contains(fold.child.key)) continue;
      if (still) {
        _disposeLater(fold);
        continue;
      }
      if (!fold.leaving) {
        fold.leaving = true;
        fold.controller.reverse().whenCompleteOrCancel(() => _drop(fold));
      }
      // It folds away under the item it followed.
      final above = index == 0 ? -1 : next.indexOf(_folds[index - 1]);
      next.insert(above + 1, fold);
    }
    _folds = next;
  }

  void _drop(_Fold fold) {
    if (!mounted || !fold.leaving || !_folds.contains(fold)) return;
    setState(() => _folds.remove(fold));
    _disposeLater(fold);
  }

  // Its transition still listens until the next frame.
  void _disposeLater(_Fold fold) => WidgetsBinding.instance
      .addPostFrameCallback((_) => fold.controller.dispose());

  @override
  void dispose() {
    for (final fold in _folds) {
      fold.controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final fold in _folds)
        SizeTransition(
          key: fold.child.key,
          sizeFactor: fold.controller.drive(CurveTween(curve: kRevealCurve)),
          alignment: Alignment.topCenter,
          child: FadeTransition(
            opacity: fold.controller,
            child: IgnorePointer(
              ignoring: fold.leaving,
              child: ExcludeSemantics(
                excluding: fold.leaving,
                child: KeyedSubtree(child: fold.child),
              ),
            ),
          ),
        ),
    ],
  );
}
