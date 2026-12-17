import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/motion/reduce_motion.dart';
import '../../../core/theme/color_tokens.dart';
import '../../../core/widgets/eddy_header.dart';
import '../../../core/widgets/eddy_scaffold.dart';
import '../models/anchor.dart';
import '../providers/anchors_provider.dart';
import '../services/nfc_tag_service.dart';
import '../widgets/anchor_editor_sheet.dart';

class AnchorsScreen extends ConsumerStatefulWidget {
  const AnchorsScreen({super.key});

  @override
  ConsumerState<AnchorsScreen> createState() => _AnchorsScreenState();
}

class _AnchorsScreenState extends ConsumerState<AnchorsScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(anchorsProvider.notifier).refreshStatus();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(anchorsProvider.notifier).refreshStatus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reduceMotion = reduceMotionOf(context);
    final state = ref.watch(anchorsProvider);
    final showBanner = state.loaded &&
        (state.availability == NfcAvailability.disabled ||
            state.availability == NfcAvailability.unsupported);
    final compact =
        showBanner && MediaQuery.textScalerOf(context).scale(14) > 21;

    return EddyScaffold(
      accentColor: c.anchors,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: CustomScrollView(
                physics: const BouncingScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: EddyHeader(
                      padding: EdgeInsets.fromLTRB(24, compact ? 8 : 36, 24, 0),
                      title: 'Anchors',
                      subtitle: 'Tap a physical tag to start a routine.',
                      accentColor: c.anchors,
                    ).enter(reduceMotion, 0),
                  ),
                  if (showBanner)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding:
                            EdgeInsets.fromLTRB(24, compact ? 8 : 16, 24, 0),
                        child: _NfcStatusBanner(
                          availability: state.availability,
                          onOpenSettings: () => ref
                              .read(anchorsProvider.notifier)
                              .openNfcSettings(),
                        ),
                      ),
                    ),
                  if (state.waterNagActive)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding:
                            EdgeInsets.fromLTRB(24, compact ? 8 : 16, 24, 0),
                        child: _ActiveWaterNagCard(
                          onStop: () => ref
                              .read(anchorsProvider.notifier)
                              .stopWaterNag(),
                        ),
                      ),
                    ),
                  if (state.anchors.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _EmptyState(
                        onAddFirst: () => showAnchorEditorSheet(context: context),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(24, compact ? 8 : 24, 24, 8),
                      sliver: SliverList.separated(
                        itemCount: state.anchors.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, i) {
                          final anchor = state.anchors[i];
                          return _AnchorCard(
                            anchor: anchor,
                            colors: c,
                            onToggle: () => ref
                                .read(anchorsProvider.notifier)
                                .toggle(anchor.id),
                            onTap: () => showAnchorEditorSheet(
                              context: context,
                              existing: anchor,
                              onDelete: () => _delete(anchor),
                            ),
                            onDelete: () => _delete(anchor),
                          ).enter(reduceMotion, 60 * i, durationMs: 350);
                        },
                      ),
                    ),
                ],
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: _AnchorsFab(
                  onPressed: () => showAnchorEditorSheet(context: context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(Anchor deleted) async {
    final notifier = ref.read(anchorsProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final c = context.colors;
    final removed = await notifier.remove(deleted.id);
    if (removed == null || !mounted) return;
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 5),
        backgroundColor: c.surfaceElevated,
        content: Text(
          'Deleted "${removed.anchor.name}"',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: c.textPrimary),
        ),
        action: SnackBarAction(
          label: 'Undo',
          textColor: c.anchorsText,
          onPressed: () =>
              notifier.restore(removed.anchor, index: removed.index),
        ),
      ),
    );
  }
}

class _AnchorsFab extends StatelessWidget {
  final VoidCallback onPressed;
  const _AnchorsFab({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final theme = Theme.of(context);
    final style = theme.textTheme.labelLarge!.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    );
    const label = 'Add anchor';
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final compact = painter.width + 100 > MediaQuery.sizeOf(context).width;
    painter.dispose();

    return Theme(
      data: theme.copyWith(
        floatingActionButtonTheme: theme.floatingActionButtonTheme.copyWith(
          extendedSizeConstraints:
              const BoxConstraints(minWidth: 48, minHeight: 52),
        ),
      ),
      child: FloatingActionButton.extended(
        tooltip: label,
        backgroundColor: c.anchors,
        foregroundColor: c.onAnchors,
        shape: const StadiumBorder(),
        elevation: 0,
        highlightElevation: 0,
        extendedPadding: const EdgeInsetsDirectional.only(start: 18, end: 22),
        extendedIconLabelSpacing: 8,
        extendedTextStyle: style,
        icon: const Icon(Icons.nfc_rounded, size: 20),
        label: Text(
          compact ? 'Add' : label,
          semanticsLabel: label,
          maxLines: 1,
        ),
        onPressed: onPressed,
      ),
    );
  }
}

class _NfcStatusBanner extends StatelessWidget {
  final NfcAvailability availability;
  final VoidCallback onOpenSettings;

  const _NfcStatusBanner({
    required this.availability,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final disabled = availability == NfcAvailability.disabled;
    final title = disabled ? 'NFC is off' : 'No NFC reader found on this phone';
    final body = disabled
        ? 'Turn on NFC in phone settings so tags can trigger your anchors.'
        : 'You can still view or remove saved anchors.';

    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: c.anchorsSubtle,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.anchorsText, width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.nfc_rounded, color: c.anchorsText, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        body,
                        style: TextStyle(fontSize: 13, color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (disabled) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton(
                    onPressed: onOpenSettings,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      backgroundColor: c.anchors,
                      foregroundColor: c.onAnchors,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Open settings',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActiveWaterNagCard extends StatelessWidget {
  final VoidCallback onStop;
  const _ActiveWaterNagCard({required this.onStop});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: c.anchorsSubtle,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.anchorsText, width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SvgPicture.asset(
                  'assets/icons/anchors/water_cup.svg',
                  width: 22,
                  height: 22,
                  colorFilter: ColorFilter.mode(c.anchorsText, BlendMode.srcIn),
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Water check-in active',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tap your confirm tag or press Stop to end vibration.',
                        style: TextStyle(fontSize: 13, color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton(
                onPressed: onStop,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: c.anchors,
                  foregroundColor: c.onAnchors,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Stop',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAddFirst;
  const _EmptyState({required this.onAddFirst});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/illustrations/anchors_empty_state.png',
              width: 220,
              height: 165,
              excludeFromSemantics: true,
            ),
            const SizedBox(height: 16),
            Text(
              'No anchors yet',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Link a sticker or card to start a sound, timer, or reminder in one tap.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: c.textSecondary),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: onAddFirst,
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: c.anchors,
                foregroundColor: c.onAnchors,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Add first anchor',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnchorCard extends StatelessWidget {
  final Anchor anchor;
  final ColorTokens colors;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _AnchorCard({
    required this.anchor,
    required this.colors,
    required this.onToggle,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final active = anchor.enabled;
    final subtitle = anchor.hasTag
        ? anchor.actionsSummary
        : 'No tag linked · ${anchor.actionsSummary}';

    return Dismissible(
      key: ValueKey(anchor.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: c.destructive.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(Icons.delete_outline_rounded, color: c.destructive),
      ),
      child: Semantics(
        button: true,
        label: '${anchor.name}, $subtitle',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: active
                    ? c.anchors.withValues(alpha: 0.35)
                    : c.border.withValues(alpha: 0.6),
                width: 0.8,
              ),
            ),
            child: Row(
              children: [
                SvgPicture.asset(
                  anchor.actions.isNotEmpty
                      ? anchor.actions.first.iconAsset
                      : 'assets/icons/anchors/tap_tag.svg',
                  width: 22,
                  height: 22,
                  colorFilter: ColorFilter.mode(
                    active ? c.anchorsText : c.textMuted,
                    BlendMode.srcIn,
                  ),
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        anchor.name,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: active ? c.textPrimary : c.textMuted,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: c.textMuted,
                            ),
                      ),
                    ],
                  ),
                ),
                Semantics(
                  label: 'Enable ${anchor.name}',
                  toggled: active,
                  child: Switch(
                    value: active,
                    onChanged: (_) => onToggle(),
                    activeThumbColor: c.anchors,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
