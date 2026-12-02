import 'package:flutter/material.dart';
import 'database_service.dart';

/// Manages global balance/amount masking across the application.
class PrivacyService {
  PrivacyService._();
  static final PrivacyService instance = PrivacyService._();

  final ValueNotifier<bool> hideBalancesNotifier = ValueNotifier<bool>(false);

  bool get isHidden => hideBalancesNotifier.value;

  Future<void> initialize() async {
    try {
      final saved = await DatabaseService.instance.getSetting('hide_balances', 'false');
      hideBalancesNotifier.value = saved == 'true';
    } catch (_) {
      // Safe fallback to visible balances if database is not yet available
    }
  }

  Future<void> setHideBalances(bool hidden) async {
    hideBalancesNotifier.value = hidden;
    try {
      await DatabaseService.instance.setSetting('hide_balances', hidden.toString());
    } catch (_) {
      // Ignore persistence errors during in-memory toggles
    }
  }

  Future<void> toggleHideBalances() async {
    await setHideBalances(!isHidden);
  }
}
