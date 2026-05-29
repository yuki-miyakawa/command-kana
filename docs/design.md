# Command Kana 設計書

## 1. 設計方針

本アプリは汎用キーマッパーではなく、左右 `Command` の単押しを `英数` / `かな` に変換する専用常駐プロセスとして設計する。

設計上の優先順位は以下。

1. 通常の `Command` 機能を壊さない。
2. 誤発火しない。
3. event callback 内の処理を最小化する。
4. レイテンシを計測できる。
5. macOS の公開 API の範囲で実装する。

## 2. 全体アーキテクチャ

```text
+-----------------------------+
| CommandKana App / Agent     |
|                             |
|  +-----------------------+  |
|  | App Lifecycle         |  |
|  | - startup             |  |
|  | - permission check    |  |
|  | - run loop management |  |
|  +-----------+-----------+  |
|              |              |
|  +-----------v-----------+  |
|  | Event Tap Controller  |  |
|  | - CGEventTapCreate    |  |
|  | - enable / disable    |  |
|  | - tap recovery        |  |
|  +-----------+-----------+  |
|              | CGEvent      |
|  +-----------v-----------+  |
|  | Command State Machine |  |
|  | - left/right state    |  |
|  | - single press judge  |  |
|  | - cancel conditions   |  |
|  +-----------+-----------+  |
|              | action       |
|  +-----------v-----------+  |
|  | Input Source Switcher |  |
|  | - Eisu                |  |
|  | - Kana                |  |
|  +-----------------------+  |
|                             |
|  +-----------------------+  |
|  | Settings / Logging    |  |
|  +-----------------------+  |
+-----------------------------+
```

## 3. 推奨実装構成

### 3.1 言語

MVP は Objective-C を推奨する。

- event tap callback は C 関数で実装する。
- アプリ起動、権限チェック、設定読み書きは Objective-C で実装する。
- UI は最小限の AppKit メニューバーアプリ、または UI なし LaunchAgent とする。

ファイル構成例:

```text
CommandKana/
  Sources/
    main.m
    AppDelegate.h
    AppDelegate.m
    CKEventTapController.h
    CKEventTapController.m
    CKCommandState.h
    CKCommandState.c
    CKInputSourceSwitcher.h
    CKInputSourceSwitcher.m
    CKSettings.h
    CKSettings.m
    CKLogger.h
    CKLogger.m
  Tests/
    CKCommandStateTests.m
```

### 3.2 フレームワーク

- `ApplicationServices.framework`
  - `CGEventTapCreate`
  - `CGEventGetFlags`
  - `CGEventGetIntegerValueField`
  - `AXIsProcessTrustedWithOptions`
- `CoreGraphics.framework`
  - Quartz event 処理。
- `AppKit.framework`
  - アプリライフサイクル、メニューバー、設定 UI。
- `Carbon.framework` または定数定義
  - virtual keycode 定数の参照。

## 4. Event Tap 設計

### 4.1 tap location

第一候補:

```objc
kCGSessionEventTap
```

理由:

- 通常ユーザー権限で扱いやすい。
- ログインセッション内のキーボードイベントを監視できる。
- `kCGHIDEventTap` は HID イベントが window server に入る地点に近いが、Apple のドキュメントでは root 権限が必要になるケースが示されており、常駐アプリとしては扱いにくい。

### 4.2 tap options

第一候補:

```objc
kCGEventTapOptionDefault
```

`kCGEventTapOptionListenOnly` はイベント変更不可の passive listener である。今回の MVP では `Command` イベントを原則通すため listen only でも検出自体は可能だが、将来 JIS キーイベント合成や抑止を検証する余地を残すため default を使う。

ただし、default tap でも原則として受け取った event をそのまま返す。意図しない抑止を避ける。

### 4.3 events of interest

```objc
CGEventMask mask =
    CGEventMaskBit(kCGEventFlagsChanged) |
    CGEventMaskBit(kCGEventKeyDown) |
    CGEventMaskBit(kCGEventKeyUp);
```

必要に応じて mouse down もキャンセル条件に含める。

## 5. キー判定

### 5.1 対象キー

macOS の virtual keycode を使って左右 `Command` を識別する。

```text
left command  = 55
right command = 54
```

`kCGEventFlagsChanged` のイベントから `kCGKeyboardEventKeycode` を取得し、左右どちらの `Command` が変化したか判断する。

### 5.2 内部状態

```c
typedef enum {
    CKCommandKeyLeft,
    CKCommandKeyRight
} CKCommandKey;

typedef struct {
    bool isDown;
    bool candidate;
    bool canceled;
    uint64_t downMachTime;
    uint64_t lastEventMachTime;
} CKCommandKeyState;

typedef struct {
    CKCommandKeyState left;
    CKCommandKeyState right;
    bool anyNonCommandModifierDuringCandidate;
    bool anyNonModifierKeyDuringCandidate;
    bool simultaneousCommandSession;
} CKCommandState;
```

状態管理は callback 内で完結できる軽量な C struct とする。ロックを避けるため event tap callback と同じスレッドでのみ更新する。

## 6. 状態遷移

### 6.1 基本

```text
IDLE
  |
  | command down
  v
CANDIDATE
  |
  | non-command key / other modifier / simultaneous command
  v
CANCELED
  |
  | command up
  v
IDLE

CANDIDATE
  |
  | same command up
  v
FIRE_EISU_OR_KANA -> IDLE
```

### 6.2 判定ルール

- `Command` press:
  - 対象キーの `isDown = true`。
  - 対象キーの `candidate = true`。
  - press 時刻を保存する。
- `Command` release:
  - `candidate == true` かつ `canceled == false` の場合だけ action を発火する。
  - 左なら `英数`、右なら `かな`。
  - 対象キー状態を reset する。
- `keyDown`:
  - いずれかの `Command` 候補が存在する場合、候補を cancel する。
- `keyUp`:
  - 原則として判定には使わない。ただしデバッグログには残せる。
- `Command` 以外の modifier:
  - 候補中に変化したら cancel する。
- 左右 `Command` 同時押し:
  - `simultaneousCommandSession = true` とし、両方 cancel する。

## 7. Event Tap Callback 疑似コード

```objc
static CGEventRef CKEventTapCallback(
    CGEventTapProxy proxy,
    CGEventType type,
    CGEventRef event,
    void *userInfo
) {
    CKRuntime *runtime = (CKRuntime *)userInfo;

    if (type == kCGEventTapDisabledByTimeout ||
        type == kCGEventTapDisabledByUserInput) {
        CKRuntimeRequestTapReenable(runtime);
        return event;
    }

    CKAction action = CKCommandStateHandleEvent(&runtime->state, type, event);

    if (action == CKActionEisu) {
        CKInputSourceSwitcherSelectEisu(runtime->switcher);
    } else if (action == CKActionKana) {
        CKInputSourceSwitcherSelectKana(runtime->switcher);
    }

    return event;
}
```

重要事項:

- 原則として `event` をそのまま返す。
- callback 内で UI 更新をしない。
- callback 内で同期ファイル I/O をしない。
- callback 内のログは ring buffer または軽量 os_log に限定する。
- 入力ソース切替が重い場合は、release 時刻を記録したうえで専用 serial queue に dispatch する。ただし dispatch による遅延を計測対象に含める。

## 8. 英数 / かな実行方式

### 8.1 方式 A: 入力ソース切替

`Text Input Source Services` 系 API または AppKit の入力ソース情報を使い、対象入力ソース ID を選択する。

実装候補 API:

```objc
TISCreateInputSourceList
TISGetInputSourceProperty
TISSelectInputSource
kTISPropertyInputSourceID
```

候補 ID 例:

```text
英数: com.apple.keylayout.US
かな: com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese
```

実際の ID は OS バージョン、IME、利用者設定により変わる可能性があるため、起動時に利用可能な入力ソースを列挙して設定へ保存する。

長所:

- 目的状態へ直接切り替えられる。
- `英数` / `かな` の現在状態に依存しにくい。

短所:

- 入力ソース ID の探索と設定が必要。
- IME 内部のモード切替と完全一致しないケースがあり得る。

### 8.2 方式 B: JIS キーイベント合成

`kVK_JIS_Eisu` / `kVK_JIS_Kana` 相当の keyDown / keyUp を合成して post する。

長所:

- JIS キーボードの物理キー操作に近い。
- 利用者が期待する `英数` / `かな` の意味に近い可能性がある。

短所:

- 合成イベントをアプリや IME がどう扱うか検証が必要。
- `Command` release 直後に合成キーを post するため、modifier flags の残留に注意が必要。

### 8.3 採用方針

MVP 実装に入る前に、方式 A と方式 B を最小実装で比較する。

比較観点:

- `Command` release から入力状態反映までの p50 / p95。
- JIS キーボードの `英数` / `かな` と同じ意味になるか。
- 日本語 IME の未確定文字がある状態で破綻しないか。
- Chrome、Safari、VS Code、Terminal など主要アプリで同じ挙動になるか。

暫定推奨は方式 A だが、JIS キーとしての意味の再現性が方式 B の方が高い場合は方式 B を採用する。

## 9. 権限設計

### 9.1 必要権限

- Accessibility 権限。

`CGEventTap` でキーボードイベントを監視・操作するには、利用者がアプリを信頼済みにする必要がある。

### 9.2 初回起動

1. `AXIsProcessTrustedWithOptions` で権限状態を確認する。
2. 権限がなければシステム設定を開くプロンプトを出す。
3. 権限付与後に event tap を作成する。

## 10. 設定設計

MVP の設定項目:

```json
{
  "leftCommandAction": "eisu",
  "rightCommandAction": "kana",
  "switchingBackend": "inputSource",
  "eisuInputSourceId": "com.apple.keylayout.US",
  "kanaInputSourceId": "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese",
  "cancelOnOtherModifier": true,
  "cancelOnMouseDown": false,
  "maxTapDurationMs": 0,
  "launchAtLogin": false
}
```

`maxTapDurationMs = 0` は上限なしを意味する。

保存先:

- MVP: `NSUserDefaults`
- CLI / LaunchAgent 構成に寄せる場合: `~/Library/Application Support/CommandKana/config.json`

## 11. ログ・計測設計

### 11.1 指標

- `command_down_to_up_ms`
- `command_up_to_action_request_us`
- `action_request_to_observed_source_change_ms`
- `candidate_cancel_reason`
- `tap_disabled_count`

### 11.2 計測方法

- イベント時刻は `mach_absolute_time()` または `CGEventGetTimestamp` を使う。
- callback 内で集計し、一定間隔でまとめて出力する。
- ベンチマークモードでは一定回数の単押し結果を CSV に出力できるようにする。

### 11.3 比較手順

1. Karabiner-Elements で同等設定を作る。
2. 本アプリで同等設定を作る。
3. 同じ Mac、同じ IME、同じキーボードで 50 回以上計測する。
4. p50 / p95 / max を比較する。

## 12. エラー処理

### 12.1 event tap 作成失敗

原因候補:

- Accessibility 権限不足。
- event tap location の選択不備。
- セキュリティ設定。

対応:

- 権限状態を再確認する。
- 利用者に設定画面への導線を提示する。
- ログに `CGEventTapCreate returned NULL` を記録する。

### 12.2 event tap 無効化

`kCGEventTapDisabledByTimeout` または `kCGEventTapDisabledByUserInput` を受けた場合:

1. callback では再有効化要求だけ記録する。
2. run loop 側で `CGEventTapEnable(tap, true)` を呼ぶ。
3. 再発が多い場合、callback 内処理が重い可能性として警告する。

### 12.3 入力ソースが見つからない

対応:

- 利用可能な入力ソース一覧を取得する。
- `英数` / `かな` に対応する候補を自動推定する。
- 推定できなければ利用者に選択を求める。

## 13. テスト設計

### 13.1 単体テスト

`CKCommandState` は純粋な状態機械としてテストする。

テストケース:

- left command down/up で `Eisu` action が返る。
- right command down/up で `Kana` action が返る。
- left command down -> keyDown C -> left command up では action なし。
- right command down -> shift down -> right command up では action なし。
- left command down -> right command down -> release では action なし。
- key repeat が来ても誤発火しない。
- command up だけ来ても action なし。

### 13.2 結合テスト

- アクセシビリティ権限ありで event tap が開始する。
- 権限なしで適切にエラー表示される。
- 入力ソース ID が存在する場合に切替できる。
- 入力ソース ID が存在しない場合に fallback する。

### 13.3 手動テスト

- `Command + C`
- `Command + V`
- `Command + Tab`
- `Command + Space`
- `Command + Shift + 4`
- 左 `Command` 単押し 20 回。
- 右 `Command` 単押し 20 回。
- 左右 `Command` 同時押し。
- 日本語変換中の `Command` 単押し。
- スリープ復帰後。
- 外付けキーボード接続後。

## 14. 配布設計

### 14.1 MVP

- ローカルビルド用 Xcode project。
- Debug / Release scheme。
- README に権限設定手順を記載。

### 14.2 配布版

- Developer ID 署名。
- notarization。
- Sparkle などの自動更新は後続課題。
- launch at login helper または ServiceManagement を使った自動起動。

## 15. リスクと対策

| リスク | 影響 | 対策 |
|---|---:|---|
| 入力ソース切替自体が遅い | 体感改善が限定的 | 方式 B の JIS キー合成と比較する |
| callback が重く event tap が無効化される | 入力監視停止 | callback を O(1) に保ち、重い処理を外へ逃がす |
| Command shortcut を単押しと誤判定する | 操作破壊 | keyDown / other modifier / simultaneous command で確実に cancel |
| IME / OS バージョンで入力ソース ID が違う | 切替失敗 | 起動時列挙と利用者選択を用意する |
| 権限が分かりにくい | 初回利用失敗 | 初回起動導線と README を整備する |

## 16. 実装ステップ

1. `CKCommandState` を C で実装し、単体テストを作る。
2. Objective-C の最小 AppKit アプリを作る。
3. Accessibility 権限チェックを実装する。
4. `CGEventTap` を作成し、`Command` イベントをログできるようにする。
5. 左右 `Command` 単押し判定を接続する。
6. 入力ソース切替方式 A の最小実装を作る。
7. JIS キー合成方式 B の最小実装を作る。
8. 方式 A / B の手動テストとレイテンシ計測を行い、採用方式を決める。
9. 採用方式を設定保存と接続する。
10. launch at login を追加する。
11. 署名・公証・配布手順を整える。
