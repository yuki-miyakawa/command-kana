# Command Kana

[English](README.md)

Command Kana は、左右の `Command` キー単押しを日本語入力切り替えに割り当てる軽量な macOS メニューバーアプリです。

- 左 `Command` 単押し: `英数`
- 右 `Command` 単押し: `かな`

US 配列の Mac キーボードで、汎用キーマッパーを常駐させずに JIS キーボードの `英数` / `かな` に近い操作感を使うためのアプリです。`Command + C`、`Command + V`、`Command + Tab`、`Command + Space` などの通常ショートカットはそのまま通します。

## プロジェクト状況

実装済み:

- Objective-C / AppKit の macOS アプリ
- メニューバー常駐アイテム
- アクセシビリティ権限の確認とシステム設定への導線
- `CGEventTap` によるキーボードイベント監視
- 左右 `Command` 単押し判定の状態機械
- ショートカット、他修飾キー、Command の反復イベント、左右同時押しによるキャンセル
- JIS の `英数` / `かな` キーイベントを合成するバックエンド
- Text Input Source Services による入力ソース直接切り替えバックエンド
- Apple / Google 日本語入力向けの入力ソース fallback ID
- `SMAppService` によるログイン時起動トグル
- レイテンシ計測を含む Debug ログ
- Command 状態機械の単体テスト

未パッケージ:

- Developer ID 署名と notarization
- 全デフォルト値を変更できる利用者向け設定 UI
- ベンチマークのエクスポート/レポート機能
- Release 配布ワークフロー

## 必要環境

- macOS
- Xcode と Xcode Command Line Tools
- 左右 `Command` を区別できるキーボード
- アプリへのアクセシビリティ権限

現在の Xcode プロジェクトは Xcode 26.x の macOS SDK でビルドされており、`MACOSX_DEPLOYMENT_TARGET = 26.2` です。古い Xcode / macOS SDK を使う場合は、ビルド前に Xcode で deployment target を調整してください。

## ビルド

リポジトリルートで実行します。

```sh
make debug
```

その他のターゲット:

```sh
make release     # Release アプリをビルド
make build       # make debug のエイリアス
make test        # 単体テストと UI テストを実行
make run         # Debug アプリをビルドして起動
make clean       # ビルド成果物を削除
make open-xcode  # Xcode プロジェクトを開く
```

Debug アプリは次に作成されます。

```text
.build/DerivedData/Build/Products/Debug/CommandKana.app
```

Xcode で `CommandKana/CommandKana.xcodeproj` を開き、`CommandKana` scheme をビルドしても構いません。

## 実行

アプリを起動します。

```sh
make run
```

初回起動時に、Command Kana はアクセシビリティ権限を確認します。権限がない場合は、メニュー項目または macOS のプロンプトから次を開きます。

```text
システム設定 > プライバシーとセキュリティ > アクセシビリティ
```

`CommandKana` を許可したら、アプリを再起動するか、メニューバー項目から `Check Permission Again` を選びます。

起動中は、メニューバーに `⌘` の項目として表示されます。メニューには次があります。

- 現在の状態
- Open Accessibility Settings
- Check Permission Again
- Launch at Login
- Quit

## 使い方

アクセシビリティ権限が付与された状態でアプリを起動すると、次のように動きます。

| 操作 | 結果 |
|---|---|
| 左 `Command` 単押し | `英数` を送信 |
| 右 `Command` 単押し | `かな` を送信 |
| `Command` を押しながら別キーを押す | 入力切り替えしない |
| `Command` を押しながら他の修飾キーを押す | デフォルトでは入力切り替えしない |
| 左右 `Command` を同時に押す | 入力切り替えしない |

このアプリは `Command` の press 時ではなく release 時に発火します。単押しだったことは、他のキーが使われないまま release された後にしか確定できないためです。この設計により、通常の `Command` ショートカットを維持します。

## 設定

設定はアプリの bundle identifier 配下の `NSUserDefaults` に保存されます。

```text
yfin.CommandKana
```

デフォルト値:

| キー | デフォルト | 意味 |
|---|---|---|
| `leftCommandAction` | `eisu` | 左 `Command` 単押し時の action |
| `rightCommandAction` | `kana` | 右 `Command` 単押し時の action |
| `switchingBackend` | `syntheticJISKey` | 入力切り替えバックエンド |
| `eisuInputSourceId` | `com.apple.keylayout.US` | `inputSource` 使用時の英数入力ソース ID |
| `kanaInputSourceId` | `com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese` | `inputSource` 使用時のかな入力ソース ID |
| `cancelOnOtherModifier` | `true` | 他修飾キーが押されたら単押し候補をキャンセルする |
| `cancelOnMouseDown` | `false` | mouse down イベントをキャンセル入力に含める |
| `maxTapDurationMs` | `0` | 最大単押し時間。`0` は上限なし |
| `launchAtLogin` | `false` | ログイン時起動の保存状態。通常はメニューから管理 |

例: JIS キーイベント合成ではなく、入力ソース直接切り替えを使う。

```sh
defaults write yfin.CommandKana switchingBackend -string inputSource
```

例: JIS キーイベント合成に戻す。

```sh
defaults write yfin.CommandKana switchingBackend -string syntheticJISKey
```

例: 右 `Command` の action を無効化する。

```sh
defaults write yfin.CommandKana rightCommandAction -string none
```

defaults を変更した後は Command Kana を再起動してください。現在の実装では、設定は起動時に読み込まれます。

## ログ

ログの subsystem:

```text
dev.local.CommandKana
```

直近のログを表示:

```sh
/usr/bin/log show --last 3m --info --style compact --predicate 'subsystem == "dev.local.CommandKana"'
```

テスト中にログを stream:

```sh
/usr/bin/log stream --style compact --predicate 'subsystem == "dev.local.CommandKana"'
```

Debug ビルドでは、次のようなレイテンシ関連メッセージを出力します。

- `command_down_to_up_ms`
- `command_up_to_action_request_us`
- `action_request_to_select_return_ms`
- `tap_disabled_count`

Release ビルドではログを最小限にし、入力された文字列を保存しない方針です。

## テスト

実行:

```sh
make test
```

Command 状態機械の単体テストでは、次を確認しています。

- 左 `Command` 単押しで `Eisu` が返る
- 右 `Command` 単押しで `Kana` が返る
- `Command + C` では入力切り替えしない
- `Command + Shift` では入力切り替えしない
- 左右 `Command` 同時押しでは入力切り替えしない
- 対応する press がない `Command` release では何もしない
- Command の反復イベントで余分な action が出ない

UI テストは macOS アプリを起動するため、ローカル環境で UI testing authorization が必要になる場合があります。`make test` が `Not authorized for performing UI testing actions` のようなエラーで失敗する場合は、システム設定で Xcode または test runner に権限を付与するか、Xcode からテストを実行してください。

## 手動確認

アクセシビリティ権限を付与した後、通常のテキスト入力欄で次を確認します。

| 操作 | 期待結果 |
|---|---|
| 左 `Command` 単押し | `英数` / alphanumeric 入力に切り替わる |
| 右 `Command` 単押し | `かな` / 日本語入力に切り替わる |
| `Command + C` | コピーが通常どおり動く |
| `Command + V` | ペーストが通常どおり動く |
| `Command + Tab` | アプリ切り替えが通常どおり動く |
| `Command + Space` | システムショートカットが通常どおり動く |
| `Command + Shift + 4` | スクリーンショットショートカットが通常どおり動く |
| 左右 `Command` を重ねて押す | 入力切り替えが誤発火しない |

## アーキテクチャ

```text
CommandKana
+-- AppDelegate
|   +-- メニューバー UI
|   +-- アクセシビリティ権限フロー
|   +-- ログイン時起動トグル
+-- EventTap
|   +-- CGEventTap の lifecycle と event callback
+-- CommandState
|   +-- 単押し判定用の pure C 状態機械
+-- InputSource
|   +-- JIS 英数/かなキーイベント合成
|   +-- TIS による入力ソース直接選択
+-- Settings
|   +-- NSUserDefaults ベースの設定
+-- Logging
    +-- os_log と mach time helper
```

event tap callback は元の event をそのまま返すため、通常の macOS 入力配送は継続されます。入力切り替えは、状態機械が有効な単押しだと判定した場合だけ要求されます。

## プライバシー

Command Kana は、`Command` の単押しと通常ショートカットを区別する目的でキーボードイベントを監視します。入力された文字列は永続保存しません。Debug ログには状態遷移、action、タイミング指標を記録しますが、テキスト入力内容は記録しません。

## 関連ドキュメント

- [要件定義](docs/requirements.md)
- [設計](docs/design.md)
- [実装手順](docs/implementation-procedure.md)
