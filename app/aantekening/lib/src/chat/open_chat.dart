/// Going from one chat to another, wherever it is chosen: from the list of
/// them, from a page it was about, from what Find has found.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/motion.dart';
import '../look/panel_dialog.dart';
import '../shell/tabs.dart';
import 'chat.dart';

/// Leaves the chat shown by [leave], asking first while the agent is at work in
/// it.
Future<void> leavingChat(
  BuildContext context,
  ChatState state,
  Future<void> Function() leave,
) async {
  if (state.phase == ChatPhase.working) {
    final go = await showAppDialog<bool>(
      context: context,
      builder: (context) => PanelDialog(
        title: '${state.agent.label} is still at work',
        content: const Text(
          'Leaving this chat stops it, and what it has not finished is '
          'lost. The chat itself is kept under Chats.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Stop it and leave'),
          ),
        ],
      ),
    );
    if (go != true || !context.mounted) return;
  }
  await leave();
}

/// Shows the chat [id] beside the page, in the place of the one shown. What
/// [context] is in may go meanwhile, as the layer does.
Future<void> openKeptChat(BuildContext context, String id) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final window = Navigator.of(context, rootNavigator: true).context;
  final chat = container.read(chatProvider);
  if (chat.id != id) {
    await leavingChat(
      window,
      chat,
      () => container.read(chatProvider.notifier).openChat(id),
    );
    if (!window.mounted || container.read(chatProvider).id != id) return;
  }
  container.read(tabsProvider.notifier).showPane(SidePane.chat);
}
