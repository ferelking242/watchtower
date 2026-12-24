import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/modules/more/settings/general/providers/doh_provider_notifier.dart';
import 'package:watchtower/modules/more/settings/general/providers/general_state_provider.dart';
import 'package:watchtower/modules/more/settings/widgets/settings_subpage_scaffold.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/services/http/doh/doh_providers.dart';
import 'package:watchtower/services/session_restore.dart';
import 'package:watchtower/utils/extensions/build_context_extensions.dart';
import 'package:super_sliver_list/super_sliver_list.dart';
import 'package:url_launcher/url_launcher.dart';

class GeneralScreen extends ConsumerWidget {
  const GeneralScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = l10nLocalizations(context)!;
    final customDns = ref.watch(customDnsStateProvider);
    final userAgent = ref.watch(userAgentStateProvider);
    final enableDiscordRpc = ref.watch(enableDiscordRpcStateProvider);
    final hideDiscordRpcInIncognito = ref.watch(
      hideDiscordRpcInIncognitoStateProvider,
    );
    final rpcShowReadingWatchingProgress = ref.watch(
      rpcShowReadingWatchingProgressStateProvider,
    );
    final rpcShowTitleState = ref.watch(rpcShowTitleStateProvider);
    final rpcShowCoverImage = ref.watch(rpcShowCoverImageStateProvider);
    final doHState = ref.watch(doHProviderStateProvider);
    final availableProviders = ref.watch(availableDoHProvidersProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return SettingsSubpageScaffold(
      title: l10n.general,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── RÉSEAU ───────────────────────────────────────────────────
              _SectionHeader(
                icon: Broken.wifi,
                label: l10n.general_section_network,
                colorScheme: colorScheme,
              ),

              ExpansionTile(
                leading: const Icon(Broken.shield_tick),
                title: Text(l10n.dns_over_https),
                subtitle: doHState.enabled
                    ? Text(
                        availableProviders[doHState.providerId ?? 0].name,
                        style: TextStyle(
                          fontSize: 11,
                          color: context.secondaryColor,
                        ),
                      )
                    : Text(
                        l10n.general_disabled,
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.error.withValues(alpha: 0.7),
                        ),
                      ),
                initiallyExpanded: doHState.enabled,
                trailing: IgnorePointer(
                  child: Switch(value: doHState.enabled, onChanged: (_) {}),
                ),
                onExpansionChanged: (value) => ref
                    .read(doHProviderStateProvider.notifier)
                    .setDoHEnabled(value),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.general_doh_subtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Broken.global,
                            color: colorScheme.primary,
                          ),
                          title: Text(l10n.dns_provider),
                          subtitle: Text(
                            availableProviders[doHState.providerId ?? 0].name,
                            style: TextStyle(
                              fontSize: 11,
                              color: context.secondaryColor,
                            ),
                          ),
                          onTap: () => _showDnsProviderDialog(
                            context,
                            ref,
                            doHState,
                            availableProviders,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              if (!doHState.enabled)
                ListTile(
                  leading: const Icon(Broken.routing),
                  onTap: () =>
                      _showCustomDnsDialog(context, ref, customDns, l10n),
                  title: Text(l10n.custom_dns),
                  subtitle: Text(
                    customDns.isEmpty ? l10n.general_system_default : customDns,
                    style: TextStyle(
                      fontSize: 11,
                      color: context.secondaryColor,
                    ),
                  ),
                ),

              ListTile(
                leading: const Icon(Broken.user),
                onTap: () =>
                    _showDefaultUserAgentDialog(context, ref, userAgent),
                title: Text(context.l10n.default_user_agent),
                subtitle: Text(
                  userAgent,
                  style: TextStyle(fontSize: 11, color: context.secondaryColor),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              const Divider(height: 8, indent: 16, endIndent: 16),

              // ── DÉMARRAGE ───────────────────────────────────────────────
              _SectionHeader(
                icon: Broken.play,
                label: Localizations.localeOf(context).languageCode == 'fr'
                    ? 'Démarrage'
                    : 'Startup',
                colorScheme: colorScheme,
              ),

              const _SessionRestoreTile(),

              const Divider(height: 8, indent: 16, endIndent: 16),

              // ── RECOMMANDATIONS ─────────────────────────────────────────
              _SectionHeader(
                icon: Broken.magicpen,
                label: l10n.general_section_recommendations,
                colorScheme: colorScheme,
              ),

              ListTile(
                leading: const Icon(Broken.star),
                title: Text(l10n.general_section_recommendations),
                subtitle: Text(
                  l10n.general_recommendations_subtitle,
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: const Icon(Broken.arrow_right_2),
                onTap: () => context.push('/recommendations'),
              ),

              const Divider(height: 8, indent: 16, endIndent: 16),

              // ── ACTIVITÉ ────────────────────────────────────────────────
              _SectionHeader(
                icon: Broken.activity,
                label: l10n.general_section_activity,
                colorScheme: colorScheme,
              ),

              SwitchListTile(
                secondary: const Icon(Broken.message),
                value: enableDiscordRpc,
                title: Text(l10n.enable_discord_rpc),
                onChanged: (value) {
                  ref.read(enableDiscordRpcStateProvider.notifier).set(value);
                  if (value) {
                    discordRpc?.connect(ref);
                  } else {
                    discordRpc?.disconnect();
                  }
                },
              ),
              SwitchListTile(
                secondary: const Icon(Broken.eye_slash),
                value: hideDiscordRpcInIncognito,
                title: Text(l10n.hide_discord_rpc_incognito),
                onChanged: (value) {
                  ref
                      .read(hideDiscordRpcInIncognitoStateProvider.notifier)
                      .set(value);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Broken.chart_21),
                value: rpcShowReadingWatchingProgress,
                title: Text(l10n.rpc_show_reading_watching_progress),
                onChanged: (value) {
                  ref
                      .read(
                        rpcShowReadingWatchingProgressStateProvider.notifier,
                      )
                      .set(value);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Broken.text),
                value: rpcShowTitleState,
                title: Text(l10n.rpc_show_title),
                onChanged: (value) {
                  ref.read(rpcShowTitleStateProvider.notifier).set(value);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Broken.image),
                value: rpcShowCoverImage,
                title: Text(l10n.rpc_show_cover_image),
                onChanged: (value) {
                  ref.read(rpcShowCoverImageStateProvider.notifier).set(value);
                },
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ],
    );
  }

  void _showDnsProviderDialog(
    BuildContext context,
    WidgetRef ref,
    DoHProviderState doHState,
    List<DoHProvider> providers,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(context.l10n.dns_provider),
          content: SizedBox(
            width: context.width(0.9),
            child: SuperListView.builder(
              shrinkWrap: true,
              itemCount: providers.length,
              itemBuilder: (_, index) {
                final p = providers[index];
                final selected = (doHState.providerId ?? 0) == p.id;
                return RadioGroup<int>(
                  groupValue: doHState.providerId ?? 0,
                  onChanged: (value) {
                    ref
                        .read(doHProviderStateProvider.notifier)
                        .setDoHProvider(value!);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: RadioListTile<int>(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    value: p.id,
                    title: Row(
                      children: [
                        Text(
                          p.name,
                          style: TextStyle(
                            fontWeight: selected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (p.region != 'Global')
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.tertiaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              p.region,
                              style: TextStyle(
                                fontSize: 9,
                                color: colorScheme.onTertiaryContainer,
                              ),
                            ),
                          ),
                      ],
                    ),
                    subtitle: Text(
                      p.description,
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(context.l10n.general_close),
            ),
          ],
        );
      },
    );
  }

  void _showCustomDnsDialog(
    BuildContext context,
    WidgetRef ref,
    String customDns,
    dynamic l10n,
  ) {
    final dnsController = TextEditingController(text: customDns);
    String dns = customDns;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            title: Text(
              context.l10n.custom_dns,
              style: const TextStyle(fontSize: 22),
            ),
            content: SizedBox(
              width: context.width(0.8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: dnsController,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    onChanged: (v) => setState(() => dns = v),
                    decoration: InputDecoration(
                      hintText: '8.8.8.8',
                      filled: false,
                      contentPadding: const EdgeInsets.all(12),
                      enabledBorder: OutlineInputBorder(
                        borderSide: const BorderSide(width: 0.4),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: const BorderSide(),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(5),
                        borderSide: const BorderSide(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        ref.read(customDnsStateProvider.notifier).set(dns);
                        Navigator.pop(ctx);
                      },
                      child: Text(context.l10n.dialog_confirm),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

/// Toggles the launch snapshot that reopens the last screen.
class _SessionRestoreTile extends StatefulWidget {
  const _SessionRestoreTile();

  @override
  State<_SessionRestoreTile> createState() => _SessionRestoreTileState();
}

class _SessionRestoreTileState extends State<_SessionRestoreTile> {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    _enabled = SessionRestore.instance.enabled;
  }

  Future<void> _setEnabled(bool value) async {
    setState(() => _enabled = value);
    await SessionRestore.instance.setEnabled(value);
  }

  @override
  Widget build(BuildContext context) {
    final french = Localizations.localeOf(context).languageCode == 'fr';
    return SwitchListTile(
      secondary: const Icon(Broken.refresh),
      value: _enabled ?? true,
      title: Text(
        french ? 'Rouvrir la dernière page' : 'Reopen the last screen',
      ),
      subtitle: Text(
        french
            ? "L'app reprend exactement là où vous l'avez quittée"
            : 'The app resumes exactly where you left it',
        style: const TextStyle(fontSize: 11),
      ),
      onChanged: _enabled == null ? null : _setEnabled,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String label;
  final ColorScheme colorScheme;

  const _SectionHeader({
    required this.icon,
    required this.label,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Row(
        children: [
          Icon(icon, size: 14, color: colorScheme.primary),
          const SizedBox(width: 6),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// User-Agent dialog
// ─────────────────────────────────────────────────────────────────────────────

void _showDefaultUserAgentDialog(
  BuildContext context,
  WidgetRef ref,
  String ua,
) {
  final uaController = TextEditingController(text: ua);
  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        return AlertDialog(
          title: Text(
            context.l10n.default_user_agent,
            style: const TextStyle(fontSize: 22),
          ),
          content: SizedBox(
            width: context.width(0.8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 10),
                TextFormField(
                  controller: uaController,
                  autofocus: true,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)...',
                    filled: false,
                    contentPadding: const EdgeInsets.all(12),
                    enabledBorder: OutlineInputBorder(
                      borderSide: const BorderSide(width: 0.4),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: const BorderSide(),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(5),
                      borderSide: const BorderSide(),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Broken.global, size: 18),
                  label: const Text('Import from Device Browser'),
                  onPressed: () async {
                    final uri = Uri.parse('https://www.whatsmyua.info/');
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 40),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  context.l10n.general_user_agent_hint,
                  style: TextStyle(fontSize: 11, color: context.secondaryColor),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      ref
                          .read(userAgentStateProvider.notifier)
                          .set(uaController.text);
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                    },
                    child: Text(context.l10n.dialog_confirm),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
