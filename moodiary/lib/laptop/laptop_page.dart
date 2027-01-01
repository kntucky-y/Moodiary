import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/moodiary_colors.dart';
import '../widgets/phone_header.dart';
import 'laptop_nav.dart';
import 'laptop_split.dart';

/// A section that is read from top to bottom: up to 960px wide on laptops,
/// behind a glass header on phones.
class LaptopPage extends StatelessWidget {
  const LaptopPage({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.back = false,
    required this.children,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  /// Shows Back on phones in a section that belongs to another.
  final bool back;
  final List<Widget> children;

  /// Centers the page and keeps the scroll bar at the window's edge.
  static EdgeInsets padding(BuildContext context) => EdgeInsets.symmetric(
    horizontal: math.max(32, (MediaQuery.sizeOf(context).width - 960) / 2),
  );

  @override
  Widget build(BuildContext context) {
    if (!LaptopScope.of(context)) {
      return Scaffold(
        extendBodyBehindAppBar: true,
        appBar: PhoneHeader(
          title: title,
          subtitle: subtitle,
          actions: actions,
          back: back,
        ),
        body: Builder(
          builder: (context) => SingleChildScrollView(
            padding: phonePagePadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      );
    }
    return Scaffold(
      body: SingleChildScrollView(
        padding: padding(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaptopPageHeader(
              title: title,
              subtitle: subtitle,
              actions: actions,
            ),
            ...children,
            const SizedBox(height: 48),
          ],
        ),
      ),
    );
  }
}

/// The title row of a page, with Back when it was opened from another one.
class LaptopPageHeader extends StatelessWidget {
  const LaptopPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Row(
      spacing: 8,
      children: [
        if (ModalRoute.canPopOf(context) ?? false)
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
          ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    color: context.mdPrimaryText,
                  ),
                ),
              ),
              if (subtitle != null)
                Text(subtitle!, style: laptopMuted(context)),
            ],
          ),
        ),
        ...actions,
      ],
    ),
  );
}

/// Cards side by side, or in one column on phones. A laptop window always
/// leaves each over 360px.
class LaptopColumns extends StatelessWidget {
  const LaptopColumns({super.key, required this.left, required this.right});

  final List<Widget> left;
  final List<Widget> right;

  @override
  Widget build(BuildContext context) {
    if (!LaptopScope.of(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [...left, ...right],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 24,
      children: [
        for (final cards in [left, right])
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 24,
              children: cards,
            ),
          ),
      ],
    );
  }
}

/// The heading of a card or a group of cards.
class LaptopHeading extends StatelessWidget {
  const LaptopHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: laptopStrong(context).copyWith(fontSize: 16)),
  );
}
