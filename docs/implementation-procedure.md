# Command Kana 実装手順書

## 進捗チェックリスト

- [ ] 前提環境を確認する
  - [x] macOS、Xcode、Xcode Command Line Tools を用意する
  - [x] 検証対象の日本語入力環境とキーボードを確認する
  - [ ] 必要に応じて `xcbeautify` などの任意ツールを用意する
- [x] Xcode プロジェクトを作成する
  - [x] macOS App プロジェクトを Objective-C / AppKit 構成で作成する
  - [x] 推奨ディレクトリ構成に整理する
  - [x] 必要フレームワークを target に追加する
  - [x] Debug 用の Signing & Capabilities を設定する
- [x] コア実装を進める
  - [x] `CKCommandState` の状態機械を実装する
  - [x] `CKInputSourceSwitcher` を実装する
  - [x] `CKEventTapController` を実装する
  - [x] `AppDelegate` から権限確認、event tap 起動、停止を接続する
  - [x] Debug ログとレイテンシ計測を追加する
- [x] テストを整備する
  - [x] `CKCommandState` の単体テストを追加する
  - [x] 通常ショートカットを壊さない条件をテストする
  - [x] event tap と入力ソース切替の手動テスト手順を確認する
- [ ] ビルドと実機確認を行う
  - [x] Debug ビルドが成功することを確認する
  - [x] Accessibility 権限不足時の挙動を確認する
  - [x] Accessibility 権限付与後に event tap が開始されることを確認する
  - [x] 左右 `Command` 単押しによる入力切替を確認する
  - [ ] 既存ショートカットが維持されることを確認する
- [ ] MVP の受け入れ条件を満たす
  - [ ] 受け入れ条件をすべて確認する
  - [ ] Karabiner-Elements との比較観点を確認する
  - [ ] 後続実装項目を整理する

## 1. この手順書の目的

この手順書は、`docs/requirements.md` と `docs/design.md` を前提に、Command Kana を未実装の状態からローカルで起動して動作確認できる状態まで進めるための実装手順を定義する。

Command Kana は macOS の `CGEventTap`、`ApplicationServices`、`AppKit`、`Text Input Source Services` を使うネイティブ macOS アプリである。そのため、実装、ビルド、実機動作確認は macOS ホスト上で行う。

devcontainer は必須にしない。Linux ベースの devcontainer では AppKit や CoreGraphics の macOS フレームワークをリンクできず、実アプリのビルドと動作確認ができないためである。devcontainer を使う場合は、Markdown 編集、設計レビュー、macOS API に依存しない C の状態機械テストなどの補助用途に限定する。

## 2. 完了状態

この手順を完了した時点で、最低限次の状態になっていること。

- macOS 上で Command Kana アプリをビルドできる。
- アプリ起動時に Accessibility 権限の不足を検出できる。
- Accessibility 権限を付与した後、`CGEventTap` によるキーイベント監視を開始できる。
- 左 `Command` 単押しで `英数` 相当の処理を要求できる。
- 右 `Command` 単押しで `かな` 相当の処理を要求できる。
- `Command + C`、`Command + V`、`Command + Tab`、`Command + Space` などの通常ショートカットを壊さない。
- Debug ビルドで、`Command` release から入力切替要求までの内部処理時間を確認できる。

## 3. 前提環境

### 3.1 必須

- macOS
- Xcode
- Xcode Command Line Tools
- Apple 標準の日本語入力、または検証対象の日本語 IME
- US 配列キーボード、または左右 `Command` を区別できるキーボード

### 3.2 推奨

- Homebrew
- `xcbeautify`
- Git

`xcbeautify` はビルドログを読みやすくするための任意ツールであり、アプリ実装には必須ではない。

## 4. 環境構築

### 4.1 Xcode をインストールする

App Store または Apple Developer サイトから Xcode をインストールする。

インストール後、次のコマンドで Command Line Tools の状態を確認する。

```sh
xcode-select -p
```

未設定の場合は次を実行する。

```sh
xcode-select --install
```

Xcode の初回起動時に追加コンポーネントのインストールを求められた場合は完了させる。

### 4.2 任意ツールをインストールする

Homebrew を使う場合のみ実行する。

```sh
brew install xcbeautify
```

Homebrew を使わない場合、この手順は省略してよい。

### 4.3 devcontainer の扱い

本プロジェクトでは devcontainer を必須にしない。

理由は次の通り。

- AppKit、ApplicationServices、CoreGraphics は macOS SDK のフレームワークであり、通常の Linux devcontainer ではビルドできない。
- Accessibility 権限、入力ソース切替、`CGEventTap` は macOS の実セッション上で検証する必要がある。
- macOS アプリの署名、実行、権限付与はホスト macOS 上で行う必要がある。

devcontainer を追加する場合は、次の用途に限定する。

- Markdown ドキュメント編集
- 静的解析用スクリプトの実行
- macOS API に依存しない純 C ロジックのテスト

MVP では devcontainer を作成しない。

## 5. プロジェクト作成

### 5.1 Xcode プロジェクトを作成する

Xcode で次の設定の macOS App プロジェクトを作成する。

| 項目 | 値 |
|---|---|
| Product Name | `CommandKana` |
| Interface | `Storyboard` または `XIB` |
| Language | `Objective-C` |
| Tests | 有効 |
| Bundle Identifier | 例: `dev.local.CommandKana` |

SwiftUI ではなく Objective-C / AppKit を使う。理由は、設計書で定義している通り、event tap callback を C 関数として小さく保ち、アプリライフサイクルと設定を Objective-C に分離するためである。

### 5.2 推奨ディレクトリ構成に整理する

作成後、次の構成に整理する。

```text
CommandKana/
  CommandKana.xcodeproj/
  CommandKana/
    main.m
    AppDelegate.h
    AppDelegate.m
    EventTap/
      CKEventTapController.h
      CKEventTapController.m
    CommandState/
      CKCommandState.h
      CKCommandState.c
    InputSource/
      CKInputSourceSwitcher.h
      CKInputSourceSwitcher.m
    Settings/
      CKSettings.h
      CKSettings.m
    Logging/
      CKLogger.h
      CKLogger.m
  CommandKanaTests/
    CKCommandStateTests.m
docs/
  requirements.md
  design.md
  implementation-procedure.md
```

`CKCommandState` は AppKit や CoreGraphics に依存しない純粋な状態機械として実装する。これにより単体テストで誤発火条件を検証しやすくする。

### 5.3 必要フレームワークを追加する

Xcode の target 設定で `Build Phases` > `Link Binary With Libraries` に次を追加する。

- `AppKit.framework`
- `ApplicationServices.framework`
- `CoreGraphics.framework`
- `Carbon.framework`

`Carbon.framework` は `kVK_JIS_Eisu`、`kVK_JIS_Kana` などの virtual keycode 定数を参照するために使う。定数を独自定義する場合でも、値の根拠をコードコメントに残す。

### 5.4 Signing & Capabilities を設定する

Debug ビルドでは次の設定にする。

| 項目 | 値 |
|---|---|
| Signing | `Automatically manage signing` を有効 |
| Team | ローカル開発で使用する Apple ID またはチーム |
| App Sandbox | 無効 |
| Hardened Runtime | Debug では任意 |

MVP では App Sandbox を有効にしない。グローバルキーイベント監視、Accessibility 権限、入力ソース切替を検証するためである。

配布版を作る段階では、Developer ID 署名、Hardened Runtime、notarization を別途設定する。

### 5.5 メニューバー常駐アプリとして設定する

Dock に通常アプリとして表示しない場合は、`Info.plist` に次を追加する。

| Key | Type | Value |
|---|---|---|
| `LSUIElement` | Boolean | `YES` |

MVP の開発中にウィンドウやデバッグ UI を表示したい場合は、`LSUIElement` を一時的に `NO` にしてもよい。ただし、最終的な MVP ではメニューバーから状態確認と終了ができるようにする。

## 6. 実装順序

実装は、入力監視から始めず、状態機械、権限、event tap、入力切替の順で進める。キー入力を扱うため、通常の `Command` ショートカットを壊さないことを各段階で確認する。

### 6.1 `CKCommandState` を実装する

目的は、左右 `Command` の press / release とキャンセル条件から、発火すべき action を決定することである。

実装する action は次の 3 種類にする。

```text
none
eisu
kana
```

判定ルールは次の通り。

| 入力 | 期待結果 |
|---|---|
| 左 `Command` down -> 左 `Command` up | `eisu` |
| 右 `Command` down -> 右 `Command` up | `kana` |
| `Command` down -> 文字キー down -> `Command` up | `none` |
| `Command` down -> `Shift` down -> `Command` up | `none` |
| 左 `Command` down -> 右 `Command` down -> release | `none` |
| `Command` up のみ | `none` |

左右 `Command` の keycode は次を使う。

```text
left command  = 55
right command = 54
```

同時押しが発生したセッションでは、左右どちらの release でも発火しない。

### 6.2 `CKCommandStateTests` を実装する

最初に `CKCommandState` の単体テストを作る。

最低限、次をテストする。

- 左 `Command` 単押しで `eisu` が返る。
- 右 `Command` 単押しで `kana` が返る。
- `Command + C` 相当では `none` が返る。
- `Command + Shift` 相当では `none` が返る。
- 左右 `Command` 同時押しでは `none` が返る。
- `Command` release だけでは `none` が返る。
- キーリピート相当の入力で誤発火しない。

この段階では `CGEventTap` に接続しない。純粋な関数または小さな struct 更新として検証する。

### 6.3 `CKSettings` を実装する

MVP では `NSUserDefaults` に設定を保存する。

初期値は次にする。

```json
{
  "leftCommandAction": "eisu",
  "rightCommandAction": "kana",
  "switchingBackend": "syntheticJISKey",
  "eisuInputSourceId": "com.apple.keylayout.US",
  "kanaInputSourceId": "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese",
  "cancelOnOtherModifier": true,
  "cancelOnMouseDown": false,
  "maxTapDurationMs": 0,
  "launchAtLogin": false
}
```

`maxTapDurationMs = 0` は長押し上限なしを意味する。

入力ソース ID は OS や IME により異なる場合があるため、固定値だけに依存しない。起動時に利用可能な入力ソースを列挙し、見つからない場合はログに候補一覧を出す。

### 6.4 Accessibility 権限チェックを実装する

`AXIsProcessTrustedWithOptions` を使い、起動時に Accessibility 権限を確認する。

権限がない場合は次を行う。

- event tap を開始しない。
- 利用者に Accessibility 権限が必要であることを表示する。
- システム設定を開くプロンプトを出す。

権限要求時は `kAXTrustedCheckOptionPrompt` を使う。プロンプトを出しても、利用者が許可した後はアプリの再起動が必要になる前提で案内する。

確認すべき表示内容は次の通り。

```text
Command Kana requires Accessibility permission to monitor Command key events.
Open System Settings and allow Command Kana under Privacy & Security > Accessibility.
```

日本語 UI にする場合は次の意味を保つ。

```text
Command Kana が Command キーの入力を監視するにはアクセシビリティ権限が必要です。
システム設定の「プライバシーとセキュリティ」>「アクセシビリティ」で Command Kana を許可してください。
```

### 6.5 `CKEventTapController` を実装する

`CGEventTapCreate` で event tap を作成する。

MVP の設定は次にする。

```objc
kCGSessionEventTap
kCGHeadInsertEventTap
kCGEventTapOptionDefault
```

監視対象 event は次にする。

```objc
CGEventMask mask =
    CGEventMaskBit(kCGEventFlagsChanged) |
    CGEventMaskBit(kCGEventKeyDown) |
    CGEventMaskBit(kCGEventKeyUp);
```

callback では原則として受け取った `event` をそのまま返す。`Command` の modifier event を抑止しない。

callback 内で行ってよい処理は次に限定する。

- event type と keycode の取得
- `CKCommandState` の更新
- action の決定
- release 時刻と action request 時刻の軽量ログ
- 入力切替処理の呼び出し、または専用 serial queue への依頼

callback 内で避ける処理は次の通り。

- UI 更新
- 同期ファイル I/O
- 大量ログ出力
- ネットワーク処理
- 重いメモリ確保

### 6.6 event tap 無効化への復旧を実装する

callback に次の type が来た場合は、event tap が無効化されている。

```objc
kCGEventTapDisabledByTimeout
kCGEventTapDisabledByUserInput
```

この場合、callback 内では復旧要求を記録するだけにする。run loop 側または controller 側で `CGEventTapEnable(tap, true)` を呼んで再有効化する。

無効化回数は `tap_disabled_count` としてログに残す。頻発する場合は callback 内処理が重い可能性が高い。

### 6.7 `CKInputSourceSwitcher` の方式 A を実装する

方式 A は入力ソース ID を指定して切り替える方式である。

使用候補 API は次の通り。

```text
TISCreateInputSourceList
TISGetInputSourceProperty
TISSelectInputSource
kTISPropertyInputSourceID
```

実装手順は次の通り。

1. 起動時に利用可能な入力ソース一覧を取得する。
2. 設定済みの `eisuInputSourceId` と `kanaInputSourceId` が存在するか確認する。
3. 存在する場合は、左右 `Command` action から `TISSelectInputSource` を呼ぶ。
4. 存在しない場合は、Debug ログに利用可能な入力ソース ID を出す。
5. 見つからない入力ソースへの切替要求ではクラッシュせず、action failed として扱う。

方式 A は目的の入力ソースへ直接移れるため、MVP の第一候補にする。

### 6.8 `CKInputSourceSwitcher` の方式 B を実装する

方式 B は JIS の `英数` / `かな` キーイベントを合成して送る方式である。

使用する keycode は Carbon の定数を使う。

```text
kVK_JIS_Eisu
kVK_JIS_Kana
```

実装手順は次の通り。

1. `CGEventCreateKeyboardEvent` で keyDown event を作る。
2. 同じ keycode で keyUp event を作る。
3. `CGEventPost` で keyDown、keyUp の順に送る。
4. 合成 event に不要な `Command` flags が残らないことを確認する。
5. Chrome、Safari、VS Code、Terminal で動作差を確認する。

方式 B は JIS キーの意味に近い可能性がある一方、IME やアプリによって挙動差があり得る。方式 A と比較してから採用を決める。

### 6.9 方式 A / B の比較を行う

方式 A と方式 B の両方を Debug ビルドで切り替えられるようにする。

比較観点は次の通り。

| 観点 | 確認内容 |
|---|---|
| 速度 | `Command` release から action request までの p50 / p95 |
| 反映 | 入力状態が期待通り `英数` / `かな` になるか |
| 互換性 | 主要アプリで同じ挙動になるか |
| 未確定文字 | 日本語変換中に破綻しないか |
| 安定性 | event tap が無効化されないか |

採用方式は計測結果を `docs/design.md` または別の検証メモに記録して決める。

### 6.10 メニューバー UI を実装する

MVP では Dock 常駐アプリではなく、メニューバー常駐を推奨する。

最低限、メニューには次を用意する。

- `Command Kana: Running` または `Command Kana: Permission Required`
- `Open Accessibility Settings`
- `Quit`

設定 UI は MVP では必須ではない。設定値は `NSUserDefaults` の初期値と Debug ログで扱う。

### 6.11 ログと計測を実装する

Debug ビルドでは次の値を記録する。

| 指標 | 意味 |
|---|---|
| `command_down_to_up_ms` | `Command` 押下から release まで |
| `command_up_to_action_request_us` | release 検出から入力切替要求まで |
| `action_request_to_observed_source_change_ms` | 入力切替要求から反映検出まで |
| `candidate_cancel_reason` | 単押し候補がキャンセルされた理由 |
| `tap_disabled_count` | event tap が無効化された回数 |

リリースビルドではキー入力内容を保存しない。ログは権限状態、event tap 状態、エラーに限定する。

## 7. ビルド手順

### 7.1 Xcode でビルドする

1. `CommandKana.xcodeproj` を Xcode で開く。
2. Scheme に `CommandKana` を選択する。
3. Configuration を `Debug` にする。
4. `Product` > `Build` を実行する。

ビルドが成功することを確認する。

### 7.2 コマンドラインでビルドする

プロジェクト作成後、リポジトリルートで次を実行する。

```sh
xcodebuild -project CommandKana/CommandKana.xcodeproj -scheme CommandKana -configuration Debug build
```

`xcbeautify` を使う場合は次のように実行する。

```sh
xcodebuild -project CommandKana/CommandKana.xcodeproj -scheme CommandKana -configuration Debug build | xcbeautify
```

パスは実際の `.xcodeproj` の配置に合わせて調整する。

## 8. テスト手順

### 8.1 単体テストを実行する

Xcode で `Product` > `Test` を実行する。

コマンドラインで実行する場合は次を使う。

```sh
xcodebuild -project CommandKana/CommandKana.xcodeproj -scheme CommandKana -configuration Debug test
```

最初に確認するテストは `CKCommandStateTests` である。event tap や入力ソース切替より先に、単押し判定が期待通りであることを確認する。

### 8.2 手動テストを実行する

Accessibility 権限を付与した後、次を順に確認する。

| 操作 | 期待結果 |
|---|---|
| 左 `Command` 単押し | `英数` 相当になる |
| 右 `Command` 単押し | `かな` 相当になる |
| `Command + C` | コピーが通常通り動く |
| `Command + V` | ペーストが通常通り動く |
| `Command + Tab` | アプリ切替が通常通り動く |
| `Command + Space` | Spotlight または入力ソース切替が通常通り動く |
| `Command + Shift + 4` | スクリーンショットが通常通り動く |
| 左右 `Command` 同時押し | `英数` / `かな` が誤発火しない |
| 日本語変換中の左 `Command` 単押し | macOS / IME の標準挙動から外れない |
| 日本語変換中の右 `Command` 単押し | macOS / IME の標準挙動から外れない |

ショートカットが 1 つでも壊れる場合は、入力切替方式ではなく `CKCommandState` または event tap callback のキャンセル条件を先に確認する。

Debug ログは次で確認する。

```sh
/usr/bin/log show --last 3m --info --style compact --predicate 'subsystem == "dev.local.CommandKana"'
```

この Mac での 2026-05-29 時点の入力ソース解決結果は次の通り。

```text
input_source_resolved action=eisu configured=com.apple.keylayout.US resolved=com.apple.keylayout.ABC
input_source_resolved action=kana configured=com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese resolved=com.apple.inputmethod.ironwood
```

Accessibility 権限がない状態では、次のログが出ることを確認済み。

```text
accessibility_trusted=false
accessibility_permission_required
```

## 9. 実行手順

### 9.1 Debug ビルドを起動する

Xcode から `Run` を実行する。

初回起動時に Accessibility 権限がない場合、アプリは権限不足を表示する。

### 9.2 Accessibility 権限を付与する

macOS のシステム設定で次を開く。

```text
System Settings > Privacy & Security > Accessibility
```

`CommandKana` を許可する。

表示されない場合は、アプリを一度終了して再起動する。Debug ビルドの場所が変わった場合、古い `CommandKana` の許可を削除してから再度許可する。

### 9.3 event tap 開始を確認する

権限付与後にアプリを再起動し、Debug ログで次を確認する。

```text
accessibility_trusted=true
event_tap_created=true
event_tap_enabled=true
```

`event_tap_created=false` の場合は、Accessibility 権限、署名状態、event tap location を確認する。

### 9.4 左右 Command の動作を確認する

テキスト入力可能なアプリを開き、次を確認する。

1. 右 `Command` を単押しする。
2. 日本語入力になることを確認する。
3. 左 `Command` を単押しする。
4. 英数入力になることを確認する。
5. `Command + C`、`Command + V` が通常通り動くことを確認する。

この段階で通常ショートカットが壊れる場合は、event tap callback が `event` をそのまま返しているか確認する。

## 10. レイテンシ計測

Debug ビルドで 50 回以上、左 `Command` と右 `Command` をそれぞれ単押しする。

最低限、次を集計する。

```text
command_up_to_action_request_us p50
command_up_to_action_request_us p95
command_up_to_action_request_us max
tap_disabled_count
candidate_cancel_reason counts
```

目標値は `Command` release 検出から入力切替要求までのアプリ内部処理 p95 が 1 ms 未満である。

実際に入力状態が反映されるまでの時間は macOS や IME の処理を含むため、別指標として扱う。

## 11. Karabiner-Elements との比較

比較は同じ Mac、同じキーボード、同じ IME、同じ入力アプリで行う。

手順は次の通り。

1. Karabiner-Elements で左 `Command` 単押しを `英数`、右 `Command` 単押しを `かな` に設定する。
2. 同じ操作を 50 回以上行う。
3. Command Kana で同じ操作を 50 回以上行う。
4. p50 / p95 / max を比較する。
5. 体感差だけではなく、release から action request までの内部処理時間を記録する。

`Command` press から release までの物理的な押下時間はアプリ側で短縮できないため、比較指標から分離する。

## 12. MVP の受け入れ条件

MVP は次を満たしたら完了とする。

- `CKCommandStateTests` が成功する。
- Accessibility 権限なしで、利用者が原因を理解できる表示になる。
- Accessibility 権限ありで event tap が開始する。
- 左 `Command` 単押しで `英数` 相当になる。
- 右 `Command` 単押しで `かな` 相当になる。
- `Command + C`、`Command + V`、`Command + Tab`、`Command + Space` が通常通り動く。
- 左右 `Command` 同時押しで誤発火しない。
- Debug ログで `command_up_to_action_request_us` を確認できる。
- 方式 A と方式 B の比較結果を記録している。

## 13. 後続実装

MVP 後に次を検討する。

- launch at login の実装
- 設定 UI の追加
- 入力ソース候補の自動推定精度向上
- 署名と notarization
- Release ビルド向けログ削減
- 配布用 README の作成
- Sparkle などによる自動更新
