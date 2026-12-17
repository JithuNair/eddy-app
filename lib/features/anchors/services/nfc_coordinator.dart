import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router.dart';
import '../../../core/theme/color_tokens.dart';
import '../providers/anchors_provider.dart';
import '../services/nfc_tag_service.dart';
import '../widgets/anchor_editor_sheet.dart';

final rootScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

typedef TagScanListener = Future<void> Function(DiscoveredNfcTag tag);

/// Coordinates foreground NFC reader sessions, cold/warm `ACTION_NDEF_DISCOVERED`
/// intents, and pairing/confirm-tag capture overrides.
class NfcCoordinator {
  final Ref _ref;
  final NfcPlatformBridge _bridge;

  TagScanListener? _overrideListener;
  bool _started = false;
  bool _handlingTag = false;

  NfcCoordinator(this._ref, this._bridge);

  Future<void> start() async {
    if (_started) return;
    _started = true;
    _bridge.setIntentHandler(_handleIntentPayload);

    final initial = await _bridge.getInitialIntentPayload();
    if (initial != null) {
      await _handleIntentPayload(initial);
    }
    await ensureReaderSession();
  }

  Future<void> onResumed() async {
    await _ref.read(anchorsProvider.notifier).refreshStatus();
    await ensureReaderSession();
  }

  Future<void> onPaused() async {
    await _bridge.stopSession();
  }

  Future<void> ensureReaderSession() async {
    final availability = await _bridge.getAvailability();
    if (availability != NfcAvailability.enabled) return;
    await _bridge.startSession(_handleDiscoveredTag);
  }

  void setOverrideListener(TagScanListener? listener) {
    _overrideListener = listener;
  }

  Future<void> _handleDiscoveredTag(DiscoveredNfcTag tag) async {
    if (_handlingTag) return;
    _handlingTag = true;
    try {
      final override = _overrideListener;
      if (override != null) {
        await override(tag);
        return;
      }
      final result = await _ref.read(anchorsProvider.notifier).handleTag(
            uidBytes: tag.uidBytes,
            fallbackPayloadBytes: tag.fallbackPayloadBytes,
          );
      await _presentResult(result);
    } finally {
      _handlingTag = false;
    }
  }

  Future<void> _handleIntentPayload(NfcIntentPayload payload) async {
    if (_handlingTag) return;
    _handlingTag = true;
    try {
      final override = _overrideListener;
      if (override != null && !payload.consumedByWaterNag) {
        await override(DiscoveredNfcTag(intentId: payload.id));
        return;
      }
      final result = await _ref.read(anchorsProvider.notifier).handleTag(
            anchorId: payload.id,
            uidHex: payload.uidHex,
            consumedByWaterNag: payload.consumedByWaterNag,
          );
      await _presentResult(result);
    } finally {
      _handlingTag = false;
    }
  }

  Future<void> _presentResult(TagExecutionResult result) async {
    if (result.navigateToFocusSession) {
      appRouter.go('/focus/session');
    }
    if (result.message != null) {
      _showSnackBar(result.message!);
    }
    if (result.unassigned && result.unassignedTagKey != null) {
      await _showUnassignedSheet(
        tagKey: result.unassignedTagKey!,
        tagHint: result.unassignedTagHint ?? '0000',
      );
    }
  }

  void _showSnackBar(String message) {
    final messenger = rootScaffoldMessengerKey.currentState;
    final ctx = rootNavigatorKey.currentContext;
    if (messenger == null || ctx == null) return;
    final c = ctx.colors;
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        backgroundColor: c.surfaceElevated,
        content: Text(
          message,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: c.textPrimary),
        ),
      ),
    );
  }

  Future<void> _showUnassignedSheet({
    required String tagKey,
    required String tagHint,
  }) async {
    final nav = rootNavigatorKey.currentState;
    final ctx = rootNavigatorKey.currentContext;
    if (nav == null || ctx == null) return;

    final shouldSetup = await nav.push<bool>(
      ModalBottomSheetRoute<bool>(
        isScrollControlled: true,
        useSafeArea: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetContext) {
          final c = sheetContext.colors;
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'New tag scanned',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Set up an anchor for this tag?',
                    style: TextStyle(fontSize: 14, color: c.textSecondary),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(sheetContext, false),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          foregroundColor: c.textSecondary,
                        ),
                        child: const Text('Not now'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => Navigator.pop(sheetContext, true),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          backgroundColor: c.anchors,
                          foregroundColor: c.onAnchors,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Set up anchor',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (shouldSetup == true && rootNavigatorKey.currentContext != null) {
      await showAnchorEditorSheet(
        context: rootNavigatorKey.currentContext!,
        prefilledTagKey: tagKey,
        prefilledTagHint: tagHint,
        prefilledOutcomeMessage: PairingScanOutcome.openAppOnlyMessage,
      );
    }
  }
}

final nfcCoordinatorProvider = Provider<NfcCoordinator>((ref) {
  return NfcCoordinator(ref, ref.read(nfcPlatformBridgeProvider));
});
