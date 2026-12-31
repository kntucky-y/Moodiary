import 'dart:async';

import 'package:flutter/material.dart' hide ButtonTheme;
import 'package:google_identity_services_web/id.dart';
import 'package:google_identity_services_web/loader.dart' as loader;

import 'google_button.dart' show kGoogleClientId;

Future<void>? _ready;

// Google keeps one callback per page, so it goes to whichever button is shown.
ValueChanged<String>? _onToken;

Future<void> _load() async {
  await loader.loadWebSdk().timeout(const Duration(seconds: 10));
  id.initialize(
    IdConfiguration(
      client_id: kGoogleClientId,
      callback: (response) {
        final token = response.credential;
        if (token != null) _onToken?.call(token);
      },
    ),
  );
}

/// Google's "Continue with Google" button. [onToken] gets the ID token that
/// the server checks.
class GoogleButton extends StatefulWidget {
  const GoogleButton({super.key, required this.width, required this.onToken});

  final double width;
  final ValueChanged<String> onToken;

  @override
  State<GoogleButton> createState() => _GoogleButtonState();
}

class _GoogleButtonState extends State<GoogleButton> {
  void _handleToken(String token) => widget.onToken(token);

  @override
  void initState() {
    super.initState();
    _onToken = _handleToken;
    _ready ??= _load();
  }

  @override
  void dispose() {
    if (_onToken == _handleToken) _onToken = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final width = widget.width.clamp(200, 400).floorToDouble();
    return SizedBox(
      width: width,
      height: 44,
      child: FutureBuilder<void>(
        future: _ready,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Google sign-in could not load. Refresh to retry.'),
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const SizedBox.shrink();
          }
          return HtmlElementView.fromTagName(
            // Google draws the button once, so a new theme or size redraws it.
            key: ValueKey((dark, width)),
            tagName: 'div',
            onElementCreated: (element) => id.renderButton(
              element,
              GsiButtonConfiguration(
                theme: dark ? ButtonTheme.filled_black : ButtonTheme.outline,
                size: ButtonSize.large,
                shape: ButtonShape.pill,
                text: ButtonText.continue_with,
                width: width,
              ),
            ),
          );
        },
      ),
    );
  }
}
