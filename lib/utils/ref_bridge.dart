import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

/// The two Riverpod operations a provider [Ref] and a [WidgetRef] share.
///
/// Restore and library-migration code runs from both a screen (a [WidgetRef])
/// and a background job (a provider [Ref]); neither type has a common base, so
/// this thin interface keeps one implementation instead of duplicating it.
abstract interface class RefBridge {
  T read<T>(ProviderListenable<T> provider);

  void invalidate(dynamic provider);
}

class _ProviderRefBridge implements RefBridge {
  const _ProviderRefBridge(this._ref);

  final Ref _ref;

  @override
  T read<T>(dynamic provider) => _ref.read(provider);

  @override
  void invalidate(dynamic provider) => _ref.invalidate(provider);
}

class _WidgetRefBridge implements RefBridge {
  const _WidgetRefBridge(this._ref);

  final WidgetRef _ref;

  @override
  T read<T>(dynamic provider) => _ref.read(provider);

  @override
  void invalidate(dynamic provider) => _ref.invalidate(provider);
}

RefBridge providerRefBridge(Ref ref) => _ProviderRefBridge(ref);

RefBridge widgetRefBridge(WidgetRef ref) => _WidgetRefBridge(ref);
