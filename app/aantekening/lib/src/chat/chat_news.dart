/// What a chat is doing while one is elsewhere: at work, waiting for an answer,
/// or done — said by a mark on its tab and in the list of chats (ADR 77).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/palette.dart';

enum ChatNews {
  /// The agent is at work.
  atWork('at work'),

  /// It waits for leave to do something.
  asks('asks something'),

  /// It is done, and has not been looked at since.
  done('done');

  const ChatNews(this.said);

  /// As it is said of a chat.
  final String said;

  /// Whether it is to be looked at.
  bool get waits => this != atWork;
}

/// What there is to say of each chat, by its id: nothing of most.
class ChatNewsBook extends Notifier<Map<String, ChatNews>> {
  @override
  Map<String, ChatNews> build() => const <String, ChatNews>{};

  /// Has [news] of the chat [id], or null for none.
  void tell(String id, ChatNews? news) {
    if (state[id] == news) return;
    state = <String, ChatNews>{
      for (final MapEntry(:key, :value) in state.entries)
        if (key != id) key: value,
      id: ?news,
    };
  }
}

final chatNewsProvider = NotifierProvider<ChatNewsBook, Map<String, ChatNews>>(
  ChatNewsBook.new,
);

/// A dot with the news of the chat [id]: grey while it is at work, yellow once
/// it is to be looked at, and nothing if there is none.
class ChatNewsMark extends ConsumerWidget {
  const ChatNewsMark(this.id, {this.padding = EdgeInsets.zero, super.key});

  final String id;

  /// Round it, while it is there.
  final EdgeInsets padding;

  static const double size = 7;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final news = ref.watch(chatNewsProvider.select((news) => news[id]));
    if (news == null) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: Semantics(
        label: news.said,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: news.waits ? Palette.yellow : null,
            border: news.waits
                ? null
                : Border.all(color: Palette.quiet, width: 1.5),
          ),
        ),
      ),
    );
  }
}
