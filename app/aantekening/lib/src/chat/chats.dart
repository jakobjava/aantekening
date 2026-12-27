/// Going from one chat to another, wherever it is chosen: from the list of
/// them, from a page it was about, from what Find has found. No chat is stopped
/// by leaving it: one at work keeps its tab, and all of them go on (ADR 77).
library;

import 'dart:async';

import 'package:aantekening_agent/aantekening_agent.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../preferences.dart';
import '../providers.dart';
import '../shell/tabs.dart';
import 'chat.dart';
import 'kept_chats.dart';

/// Shows the chat [id] kept. What [context] is in may go meanwhile, as the layer
/// does.
void openKeptChat(BuildContext context, String id) => ProviderScope.containerOf(
  context,
  listen: false,
).read(chatsProvider).show(id);

/// The chats, to go to one and to begin and end them.
final chatsProvider = Provider<Chats>(Chats.new);

class Chats {
  Chats(this._ref);

  final Ref _ref;

  TabsController get _tabs => _ref.read(tabsProvider.notifier);

  ChatController _chat(String id) => _ref.read(chatProvider(id).notifier);

  /// Shows the chat [id]: in its tab, or in the place of the chat in view,
  /// which keeps its tab while the agent is at work in it.
  void show(String id) {
    final before = _ref.read(tabsProvider).chatInView;
    final left = before == null || before == id
        ? null
        : _ref.read(chatProvider(before));
    _tabs.showChat(id, keep: left?.atWork ?? false);
    // Nothing was asked in it, and nothing is lost with it.
    if (left != null && !left.asked && !_inTab(left.id)) _chat(left.id).leave();
  }

  bool _inTab(String id) =>
      _ref.read(tabsProvider).tabs.any((tab) => tab.chatId == id);

  /// Begins a chat with the agent chosen last — the one in view, if nothing has
  /// been asked in that yet.
  void begin() {
    final shown = _ref.read(tabsProvider).chatInView;
    if (shown != null && _ref.read(chatProvider(shown)).transcript.isEmpty) {
      show(shown);
    } else {
      show(Ulid.generate());
    }
  }

  /// Talks with [agent] from the chat [id]: in it, if nothing has been asked
  /// there; else in a new one, which takes along what was typed.
  void talkWith(AgentKind agent, {required String from}) {
    final chat = _ref.read(chatProvider(from));
    if (agent == chat.agent) return;
    _ref.savePreference(agentKey, agent.name);
    if (!chat.asked) {
      unawaited(_chat(from).beWith(agent));
      return;
    }
    final next = Ulid.generate();
    _chat(next).draft = _chat(from).draft;
    _chat(from).draft = '';
    show(next);
  }

  /// Puts the chat [id] in the bin, its agent let go of; a tab that has it has a
  /// new one.
  Future<void> forget(String id) async {
    final store = await _ref.read(storeProvider.future);
    await _chat(id).forget();
    await store.chats.deleteChat(id);
    _tabs.replaceChat(id, Ulid.generate());
    if (_ref.read(preferencesProvider).value?[lastChatKey] == id) {
      _ref.savePreference(lastChatKey, null);
    }
    _ref
      ..invalidate(chatProvider(id))
      ..read(chatsRevisionProvider.notifier).bump();
  }
}
