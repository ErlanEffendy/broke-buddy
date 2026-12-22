import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

/// Shows the branded splash once while the app starts, then swaps to [child].
class SplashGate extends StatefulWidget {
  final Widget child;

  const SplashGate({super.key, required this.child});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _showSplash = false);
        }
      });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: _showSplash
          ? _SplashView(key: const ValueKey('splash'), animation: _controller)
          : KeyedSubtree(
              key: const ValueKey('shell'),
              child: widget.child,
            ),
    );
  }
}

class _SplashView extends StatelessWidget {
  final Animation<double> animation;

  const _SplashView({super.key, required this.animation});

  @override
  Widget build(BuildContext context) {
    final eased = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.0, 0.65, curve: Curves.easeOutCubic),
    );
    return Scaffold(
      backgroundColor: AppColors.transparent,
      body: SafeArea(
        child: Center(
          child: FadeTransition(
            opacity: eased,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(eased),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrandMark(size: 148),
                  const SizedBox(height: 20),
                  Text(
                    'Broke Buddy',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.5,
                          color: AppColors.ink,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
