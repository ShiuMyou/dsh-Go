// The ＋ panel's 本对话的权限 sheet must show the default new chats really get:
// on this phone 完全权限 is the app's own switch, not the engine's
// `permission.defaultPreset`. Before the fix the sheet read only the engine
// value, so it kept saying 工作区内修改 after 完全权限 was made the default, and
// hid 设为新对话默认 when the session was on 工作区内修改 while that switch was on.

import 'package:dsh_app/pets/pet_overlay_actions.dart';
import 'package:dsh_app/pets/pet_state.dart';
import 'package:dsh_app/runtime/runtime_state.dart';
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/hosts_state.dart';
import 'package:dsh_app/state/session_modes.dart';
import 'package:dsh_app/state/settings_state.dart';
import 'package:dsh_app/ui/chat/widgets/plus_panel.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/support/harness.dart';
import '../plugins/support/fake_plugin_host.dart';
import '../shell/golden_harness.dart' show FakeRuntime, FakeSettings, runningStatus;

void main() {
  Future<ProviderContainer> pumpSheet(
    WidgetTester tester, {
    required String sessionPreset,
    required bool autoApprove,
  }) async {
    SharedPreferences.setMockInitialValues({});
    usePhoneView(tester);
    final carrier = FakePluginCarrier();
    final client = DshClient.withCarrier(carrier);
    addTearDown(client.close);
    carrier.handlers['settings/describe'] = (_) => {
      'writable': true,
      'namespaces': [
        {'ns': 'permission', 'value': <String, Object?>{}, 'revision': 4},
      ],
    };
    carrier.handlers['permissionPresets/catalog'] = (_) => {
      'options': [
        {'value': 'workspace-write', 'name': 'workspace-write'},
        {'value': 'danger-full-access', 'name': 'danger-full-access'},
      ],
      'defaultPreset': 'workspace-write',
    };
    carrier.handlers['session/projections'] = (_) => {
      'kind': 'sequenced',
      'asOfSeq': 1,
      'values': {
        'permissions': {'currentValue': sessionPreset},
      },
    };
    carrier.handlers['settings/mutate'] = (_) => {
      'ns': 'permission',
      'value': {'defaultPreset': 'workspace-write'},
      'revision': 5,
    };
    await tester.pumpWidget(
      testApp(
        const Scaffold(body: SessionPermissionPage(sessionId: 's1')),
        overrides: [
          sessionModesProvider.overrideWith((ref, id) => SessionModes(preset: sessionPreset)),
          activeConnectionProvider.overrideWith((ref) => AsyncData(HostConnection(client: client, isLocal: true))),
          localRuntimeProvider.overrideWith(() => FakeRuntime(LocalRuntimeState(loaded: true, status: runningStatus))),
          settingsProvider.overrideWith(() => FakeSettings(AppSettings(loaded: true, autoApproveCommands: autoApprove))),
          petHostChoicesProvider.overrideWithValue(const [PetHostChoice(HostRef.local, '本机')]),
        ],
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(SessionPermissionPage)));
  }

  testWidgets('自动批准开着时，面板显示真正的默认，并允许设回工作区', (tester) async {
    final container = await pumpSheet(
      tester,
      sessionPreset: 'workspace-write',
      autoApprove: true,
    );

    // The engine still says 工作区内修改, but new chats get 完全权限.
    expect(find.text('新对话默认：完全权限'), findsOneWidget);
    expect(find.text('设为新对话默认'), findsOneWidget);

    await tester.tap(find.text('设为新对话默认'));
    await tester.pumpAndSettle();

    expect(container.read(settingsProvider).autoApproveCommands, isFalse);
    expect(find.text('新对话默认：工作区内修改'), findsOneWidget);
    expect(find.text('设为新对话默认'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('把完全权限设为默认后面板立即显示完全权限', (tester) async {
    final container = await pumpSheet(tester, sessionPreset: 'danger-full-access', autoApprove: false);

    expect(find.text('新对话默认：工作区内修改'), findsOneWidget);
    expect(find.text('设为新对话默认'), findsOneWidget);

    await tester.tap(find.text('设为新对话默认'));
    await tester.pumpAndSettle();
    expect(find.text('开启完全权限？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '开启完全权限'));
    await tester.pumpAndSettle();

    expect(container.read(settingsProvider).autoApproveCommands, isTrue);
    expect(find.text('新对话默认：完全权限'), findsOneWidget);
    expect(find.text('设为新对话默认'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}