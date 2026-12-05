import 'package:flutter/material.dart';

/// Makes a short empty/error state reachable by a pull-to-refresh gesture.
class RefreshableStateView extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final Widget child;

  const RefreshableStateView({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
