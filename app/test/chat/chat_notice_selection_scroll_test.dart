// 错误详情的选字沿用作者原来的控件（只读 SelectableText），修的是列表：
// 它选字时发的 reveal 请求以前落回 Flutter 的默认实现，会把这行摆到视口底
// ——也就是输入条后面。现在每行都带一个 _ListReveal，按 [topInset, 输入条上沿]
// 的矩形自己算，目标已经可见就一动不动。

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

const bottomInset = 72.0;

/// 上方先放够多历史，让列表能滚、最后一行的错误停在贴底位置。
Future<void> mountFailure(WidgetTester tester) async {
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
      Scaffold(body: ChatList(sessionId: 's1', topInset: 24, bottomInset: bottomInset)),
      overrides: harness.overrides,
    ),
  );
  await pumpFrames(tester, 4);
}

ScrollPosition listPosition(WidgetTester tester) =>
    tester.widget<CustomScrollView>(find.byType(CustomScrollView)).controller!.position;

/// 展开后的详情：一行错误码 + 原文。
Finder details() => find.textContaining('insufficient balance');

Future<EditableTextState> expandDetails(WidgetTester tester) async {
  expect(details(), findsNothing);
  await tester.tap(find.byType(NoticeRow));
  await tester.pumpAndSettle();
  expect(details(), findsOneWidget);
  // 详情就是一个只读 EditableText:作者原来的控件。
  final editor = tester.state<EditableTextState>(find.byType(EditableText));
  expect(editor.widget.readOnly, isTrue);
  return editor;
}

/// 长按原文里的 `insufficient`,选中那一个词。
Future<void> selectRawError(WidgetTester tester, EditableTextState editor) async {
  final text = editor.textEditingValue.text;
  final at = text.indexOf('insufficient');
  expect(at, greaterThanOrEqualTo(0));
  final boxes = editor.renderEditable.getBoxesForSelection(
    TextSelection(baseOffset: at, extentOffset: at + 'insufficient'.length),
  );
  await tester.longPressAt(editor.renderEditable.localToGlobal(boxes.first.toRect().center));
  await tester.pumpAndSettle();
  expect(editor.textEditingValue.selection.isCollapsed, isFalse, reason: '长按应该选中一个词');
}

void main() {
  setUpAll(loadTestFonts);

  testWidgets('选中错误详情时列表不动，文字留在输入条上方', (tester) async {
    await mountFailure(tester);
    final editor = await expandDetails(tester);

    final before = listPosition(tester).pixels;
    final editorBottom = tester.getRect(find.byType(EditableText)).bottom;
    await selectRawError(tester, editor);

    expect(listPosition(tester).pixels, before, reason: '选中错误详情不该移动列表');
    // 输入条上沿：视口底再往上 bottomInset。
    final composerTop = tester.getRect(find.byType(CustomScrollView)).bottom - bottomInset;
    expect(
      tester.getRect(find.byType(EditableText)).bottom,
      lessThanOrEqualTo(composerTop),
      reason: '错误详情不能被挪到输入条后面',
    );
    expect(tester.getRect(find.byType(EditableText)).bottom, closeTo(editorBottom, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('工具条仍是作者那套（复制/全选），没有消息菜单的「引用」', (tester) async {
    await mountFailure(tester);
    final editor = await expandDetails(tester);
    await selectRawError(tester, editor);

    expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
    expect(find.text(appL10n.chatQuote), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('列表照样能用手指滚，不被 reveal 拦截挡住', (tester) async {
    await mountFailure(tester);
    final position = listPosition(tester);
    final before = position.pixels;
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(position.pixels, lessThan(before - 60));
    expect(tester.takeException(), isNull);
  });
}
