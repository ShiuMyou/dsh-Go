// 错误详情展开后的原文，选字方式和消息正文一样：SelectionArea，不是只读
// EditableText。后者一选就发 showOnScreen，居中锚定的列表会把它摆到视口底
// （输入条后面），而这条路径没有 reveal 请求，列表就不会动。

import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/state/chat_state.dart';
import 'package:dsh_app/ui/chat/chat_list.dart';
import 'package:dsh_app/ui/chat/widgets/notice_row.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/sample_chat.dart';

const rawError =
    'custom-tianshu-ds API error (403): {"message":"insufficient balance","type":"billing_error"}';

/// A failed turn as the transcript folds it: the raw message rides in [text],
/// the code and the same raw message make the expanded details.
NoticeChatItem failedTurn() => NoticeChatItem(
  seq: 40,
  kind: 'error',
  text: rawError,
  failure: const LlmFailure(code: 'AUTH', message: rawError),
);

/// 上方先放够多历史，让列表能滚、最后一行的错误停在贴底位置。
Future<void> mountFailure(WidgetTester tester, {ValueChanged<String>? onQuote}) async {
  usePhoneView(tester);
  final harness = ChatHarness(
    session: 's1',
    states: {
      's1': ChatState(
        loading: false,
        items: [
          user(1, 'run the build'),
          assistant(2, List.filled(40, '上一条回复的内容。').join('\n\n')),
          failedTurn(),
        ],
      ),
    },
  );
  await tester.pumpWidget(
    testApp(
      Scaffold(
        body: ChatList(sessionId: 's1', topInset: 24, bottomInset: 72, onQuote: onQuote),
      ),
      overrides: harness.overrides,
    ),
  );
  await pumpFrames(tester, 4);
}

ScrollPosition listPosition(WidgetTester tester) =>
    tester.widget<CustomScrollView>(find.byType(CustomScrollView)).controller!.position;

/// 展开后的详情：一行错误码 + 原文。
Finder details() => find.textContaining('insufficient balance');

/// 选中原文里的 `insufficient`，返回它的段落。
Future<RenderParagraph> selectRawError(WidgetTester tester) async {
  final paragraph = tester.renderObject<RenderParagraph>(details());
  final text = paragraph.text.toPlainText();
  final at = text.indexOf('insufficient');
  final word = paragraph
      .getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + 'insufficient'.length))
      .first;
  await tester.longPressAt(paragraph.localToGlobal(word.toRect().center));
  await tester.pumpAndSettle();
  return paragraph;
}

Future<void> expandDetails(WidgetTester tester) async {
  expect(details(), findsNothing);
  await tester.tap(find.byType(NoticeRow));
  await tester.pumpAndSettle();
  expect(details(), findsOneWidget);
}

void main() {
  setUpAll(loadTestFonts);

  testWidgets('选中错误详情时列表不动，工具条和回复上的一致', (tester) async {
    await mountFailure(tester, onQuote: (_) {});
    await expandDetails(tester);

    final before = listPosition(tester).pixels;
    final paragraph = await selectRawError(tester);

    expect(listPosition(tester).pixels, before, reason: '选中错误详情不该移动列表');
    expect(paragraph.selections.where((selection) => !selection.isCollapsed), isNotEmpty, reason: '长按应该选中一个词');

    // 和消息正文同一个工具条：复制、引用、分享、朗读、更多、全选。
    expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
    expect(find.text(appL10n.chatQuote), findsOneWidget);
    expect(find.text(appL10n.speechReadAloud), findsOneWidget);
    expect(find.text(appL10n.commonMore), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('只读会话（没有 onQuote）不出「引用」，其余照旧', (tester) async {
    await mountFailure(tester);
    await expandDetails(tester);

    final before = listPosition(tester).pixels;
    await selectRawError(tester);

    expect(listPosition(tester).pixels, before);
    expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
    expect(find.text(appL10n.chatQuote), findsNothing);
    expect(find.text(appL10n.speechReadAloud), findsOneWidget);
    expect(find.text(appL10n.commonMore), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('错误详情上的「更多」打开消息菜单', (tester) async {
    mockClipboard(tester);
    await mountFailure(tester, onQuote: (_) {});
    await expandDetails(tester);
    await selectRawError(tester);

    await tester.tap(find.text(appL10n.commonMore));
    await tester.pumpAndSettle();

    expect(find.text(appL10n.commonCopy), findsWidgets);
    expect(find.text(appL10n.chatSelectText), findsOneWidget);
    await tester.tap(find.text(appL10n.commonCopy).last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
