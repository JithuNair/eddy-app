import '../../../core/motion/reduce_motion.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/color_tokens.dart';
import '../../../core/theme/eddy_theme.dart';
import '../../../core/widgets/eddy_scaffold.dart';
import '../../../core/widgets/eddy_header.dart';
import '../../../core/widgets/ripple_circle.dart';

class RegulateScreen extends StatelessWidget {
  const RegulateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reduceMotion = reduceMotionOf(context);
    return EddyScaffold(
      accentColor: c.regulate,
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: EddyHeader(
                title: 'Regulate',
                subtitle: 'Ground yourself first. Everything else follows.',
                accentColor: c.regulate,
              ).enter(reduceMotion, 0),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _RegulateCard(
                    title: 'Physiological Sigh',
                    subtitle: 'Fastest relief for acute spikes',
                    description:
                        'Double inhale through nose, long exhale. Offloads CO₂ faster than any other breath pattern.',
                    iconAsset: 'assets/icons/regulate/physiological_sigh.png',
                    tag: 'FASTEST ACTING',
                    color: c.regulate,
                    subtle: c.regulateSubtle,
                    onTap: () => context.go('/regulate/sigh'),
                  ).enter(reduceMotion, 80),
                  const SizedBox(height: 14),
                  _RegulateCard(
                    title: 'Box Breathing',
                    subtitle: 'Steady, rhythmic reset',
                    description:
                        'Inhale 4 · hold 4 · exhale 4 · hold 4. Used by special forces to stay calm under pressure.',
                    iconAsset: 'assets/icons/regulate/box_breathing.png',
                    tag: 'STRUCTURED',
                    color: c.regulate,
                    subtle: c.regulateSubtle,
                    onTap: () => context.go('/regulate/box'),
                  ).enter(reduceMotion, 160),
                  const SizedBox(height: 14),
                  _RegulateCard(
                    title: '5-4-3-2-1 Grounding',
                    subtitle: 'Anchor to the present moment',
                    description:
                        '5 things you see · 4 hear · 3 touch · 2 smell · 1 taste. Breaks dissociation fast.',
                    iconAsset: 'assets/icons/regulate/grounding.png',
                    tag: 'SENSORY',
                    color: c.regulate,
                    subtle: c.regulateSubtle,
                    onTap: () => context.go('/regulate/grounding'),
                  ).enter(reduceMotion, 240),

                  // ── Labour breathing — separate, warmer section ────────────
                  const SizedBox(height: 32),
                  const _LabourSectionHeader()
                      .enter(reduceMotion, 320, slide: false),
                  const SizedBox(height: 14),
                  const _LabourCard().enter(reduceMotion, 400),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Labour section ─────────────────────────────────────────────────────────────
// Warmer palette than the ADHD tools — different context, different user.

class _LabourSectionHeader extends StatelessWidget {
  const _LabourSectionHeader();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        Text('FOR LABOUR',
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: c.labourText)),
        const SizedBox(width: 12),
        Expanded(
            child: Divider(color: c.border.withValues(alpha: 0.6), height: 1)),
      ],
    );
  }
}

class _LabourCard extends StatefulWidget {
  const _LabourCard();

  @override
  State<_LabourCard> createState() => _LabourCardState();
}

class _LabourCardState extends State<_LabourCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final base = _pressed ? c.surfaceElevated : c.surface;
    final warm = c.labour;
    final warmSubtle = c.labourSubtle;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        context.go('/regulate/labour');
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: motionDuration(context, const Duration(milliseconds: 120)),
        child: AnimatedContainer(
          duration: motionDuration(context, const Duration(milliseconds: 150)),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              // Blend before interpolation so EddyGlow.card shadow cannot bleed through.
              colors: [
                Color.alphaBlend(
                  warm.withValues(alpha: _pressed ? 0.14 : 0.09),
                  base,
                ),
                base,
              ],
            ),
            borderRadius: EddyRadius.card,
            border: Border.all(
              color: _pressed
                  ? warm.withValues(alpha: 0.4)
                  : warm.withValues(alpha: 0.2),
              width: 0.8,
            ),
            boxShadow: EddyGlow.card(c),
          ),
          child: _CardLayout(
            icon: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: warmSubtle,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Image.asset('assets/icons/regulate/labour_breathing.png', width:44,height:44,excludeFromSemantics:true),
            ),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Text('Labour Breathing',
                        style: Theme.of(context).textTheme.titleMedium),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: warmSubtle,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                            color: warm.withValues(alpha: 0.2), width: 0.5),
                      ),
                      child: Text('5 TECHNIQUES',
                          style: EddyText.tag(c.labourText)),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text('Breathe through every stage',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: c.labourText)),
                const SizedBox(height: 8),
                Text(
                    'Guided rhythms from early labour to pushing, plus a contraction timer.',
                    style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RegulateCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final String description;
  final String iconAsset;
  final String tag;
  final Color color;
  final Color subtle;
  final VoidCallback onTap;

  const _RegulateCard({
    required this.title,
    required this.subtitle,
    required this.description,
    required this.iconAsset,
    required this.tag,
    required this.color,
    required this.subtle,
    required this.onTap,
  });

  @override
  State<_RegulateCard> createState() => _RegulateCardState();
}

class _RegulateCardState extends State<_RegulateCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final base = _pressed ? c.surfaceElevated : c.surface;
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: motionDuration(context, const Duration(milliseconds: 120)),
        child: AnimatedContainer(
          duration: motionDuration(context, const Duration(milliseconds: 150)),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              // Blend before interpolation so EddyGlow.card shadow cannot bleed through.
              colors: [
                Color.alphaBlend(
                  widget.color.withValues(alpha: _pressed ? 0.10 : 0.07),
                  base,
                ),
                base,
              ],
            ),
            borderRadius: EddyRadius.card,
            border: Border.all(
              color: _pressed
                  ? widget.color.withValues(alpha: 0.3)
                  : c.border.withValues(alpha: 0.6),
              width: 0.5,
            ),
            boxShadow: EddyGlow.card(c),
          ),
          child: _CardLayout(
            icon:
                // Icon box with ripple
                SizedBox(
              width: 52,
              height: 52,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (!reduceMotionOf(context))
                    RippleCircle(
                      color: widget.color,
                      size: 52,
                      ringCount: 2,
                      period: const Duration(seconds: 4),
                    ),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: widget.subtle,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Image.asset(
                        widget.iconAsset,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: widget.color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                            color: widget.color.withValues(alpha: 0.2),
                            width: 0.5),
                      ),
                      child: Text(widget.tag,
                          style: EddyText.tag(c.textFor(widget.color))),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  widget.subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: c.textFor(widget.color),
                      ),
                ),
                const SizedBox(height: 8),
                Text(widget.description,
                    style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CardLayout extends StatelessWidget {
  const _CardLayout({required this.icon, required this.content});

  final Widget icon;
  final Widget content;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth <
          68 + MediaQuery.textScalerOf(context).scale(16) * 10) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [icon, const SizedBox(height: 12), content],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [icon, const SizedBox(width: 16), Expanded(child: content)],
      );
    });
  }
}
