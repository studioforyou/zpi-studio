import 'package:flutter/material.dart';
import 'package:mobile/app/theme/client/client_theme.dart';

/// Gives the form fields below it the client size of typed text. Labels and
/// padding come from the client input theme.
class ClientFormTheme extends StatelessWidget {
  const ClientFormTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!context.inClientTheme) return child;
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.copyWith(bodyLarge: context.ct.text.field),
      ),
      child: child,
    );
  }
}
