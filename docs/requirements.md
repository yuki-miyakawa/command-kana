# Command Kana 要件定義書

## 1. 背景

US 配列の Mac で、JIS 配列 Mac の `英数` / `かな` と同等の入力切替を左右 `Command` キーの単押しに割り当てたい。
現在は Karabiner-Elements で実現しているが、利用者は体感上の遅延を感じている。

本プロジェクトでは、用途を `Command` 単押しによる `英数` / `かな` 切替に限定した軽量な macOS ネイティブアプリケーションを作成し、通常の `Command` 修飾キー機能を維持したまま、単押しだけを入力切替として扱う。

なお、`Command` の通常機能を維持するには「単押しだった」と確定できるのは原則 release 時点である。そのため、改善対象は `Command` press からの即時発火ではなく、release 検出後から入力切替要求までの遅延である。

## 2. 目的

- 左右 `Command` キーの単押しで、日本語入力状態を高速に切り替える。
- `Command + C`、`Command + Tab`、`Command + Space` など既存のショートカットを破壊しない。
- Karabiner-Elements より狭い機能範囲に絞り、処理経路と設定面を単純化する。
- 実装方式を計測可能にし、体感ではなくレイテンシ指標で改善を判断できるようにする。
- Karabiner-Elements の遅延原因が「機能の豊富さ」なのか、「単押し判定の timeout / 設定 / 入力ソース切替処理」なのかを比較できるようにする。

## 3. スコープ

### 3.1 対象

- macOS 常駐アプリ、または LaunchAgent として動作する軽量バックグラウンドプロセス。
- US 配列キーボード利用者。
- デフォルト割当:
  - 左 `Command` 単押し: `英数`
  - 右 `Command` 単押し: `かな`
- アクティブアプリを問わないグローバル入力監視。
- アクセシビリティ権限が必要な場合の検出と案内。

### 3.2 非対象

- Karabiner-Elements の代替となる汎用キーマッピング機能。
- 複雑な条件分岐、アプリ別プロファイル、デバイス別プロファイル。
- キーボード配列そのものの変更。
- IME の変換エンジン実装。
- iOS / iPadOS / Windows / Linux 対応。

## 4. 利用者シナリオ

1. 利用者がアプリを起動する。
2. 初回起動時、必要な macOS 権限が不足していれば設定画面への導線を表示する。
3. 利用者が左 `Command` を単押しする。
4. アプリは通常の `Command` 修飾キー動作を妨げず、キー release 時に `英数` 相当の入力切替を行う。
5. 利用者が右 `Command` を単押しする。
6. アプリはキー release 時に `かな` 相当の入力切替を行う。
7. 利用者が `Command + C` などのショートカットを押す。
8. アプリは入力切替を行わず、ショートカットを通常どおり通す。

## 5. 機能要件

### FR-001 グローバルキーイベント監視

- アプリはシステム全体のキーイベントを監視できること。
- 監視対象は最小限とし、少なくとも `flagsChanged`、`keyDown`、`keyUp` を扱う。
- `NSEvent` の global monitor はイベントを変更・抑止できないため、設計上は `CGEventTap` を優先する。

参考: Apple Developer Documentation の `NSEvent.addGlobalMonitorForEvents` はイベントの観察はできるが変更や配送停止はできないと説明している。`CGEvent` は Quartz event tap により低レベルイベントへアクセスできる。

### FR-002 Command 単押し判定

- 左右 `Command` の press / release を個別に判定できること。
- `Command` press から release までの間に他キー入力がない場合のみ単押しと判定すること。
- `Command` を押しながら別キーが押された場合、その `Command` release では入力切替しないこと。
- 左右 `Command` を同時、または重ねて押した場合の挙動を定義し、誤発火を防ぐこと。

### FR-003 通常 Command 機能の維持

- `Command` を修飾キーとして使うショートカットを維持すること。
- `Command` の modifier event は原則として OS / アプリへ通すこと。
- 単押し判定のために必要な内部状態を保持しても、対象アプリ側に `Command` 押下状態の不整合を起こさないこと。

### FR-004 英数 / かなの実行

- 左 `Command` 単押し時に `英数` 相当の操作を実行すること。
- 右 `Command` 単押し時に `かな` 相当の操作を実行すること。
- 実行方式は次のいずれかを選択可能にする。
  - 入力ソース ID を指定して切り替える方式。
  - JIS の `英数` / `かな` キーイベントを合成送出する方式。
- MVP 着手前に両方式を最小実装で比較し、速度と JIS キー互換性の結果で採用方式を決める。

### FR-005 設定

- 最低限、以下を設定できること。
  - 左 `Command` 単押しの動作。
  - 右 `Command` 単押しの動作。
  - アプリ起動時に自動開始するか。
  - 入力切替方式。
- 設定 UI は MVP では必須ではない。設定ファイルまたは UserDefaults で代替可能とする。

### FR-006 権限状態の確認

- アクセシビリティ権限が不足している場合、アプリは検出して利用者に通知すること。
- 権限不足時はイベント監視を開始できない、または期待どおり動作しないことを明示すること。

### FR-007 ログと計測

- デバッグビルドでは次の情報を記録できること。
  - `Command` press / release の検出時刻。
  - 単押し判定結果。
  - 入力切替要求時刻。
  - 入力切替完了を検出できる場合は完了時刻。
- リリースビルドでは標準ログを最小限にし、キー入力内容を保存しないこと。

## 6. 非機能要件

### NFR-001 レイテンシ

- `Command` release 検出から入力切替要求までのアプリ内部処理は p95 で 1 ms 未満を目標とする。
- 実際の入力状態反映は macOS 側の入力ソース切替処理に依存するため、別指標として測定する。
- Karabiner-Elements との差分は同一環境・同一操作で比較する。
- `Command` press から release までの物理的な押下時間はアプリでは短縮できないため、レイテンシ指標から分離する。

### NFR-002 安定性

- イベントタップが macOS により無効化された場合、自動で再有効化を試みること。
- アプリ終了時に event tap、run loop source、observer を確実に破棄すること。
- 修飾キー状態が stuck しないことを最重要とする。

### NFR-003 CPU / メモリ

- 通常待機時の CPU 使用率はほぼ 0% を目標とする。
- 常駐プロセスのメモリ使用量は小さく保つ。MVP ではメニューバー UI を含めても数十 MB 程度を上限目安とする。

### NFR-004 セキュリティ / プライバシー

- キー入力内容を永続保存しないこと。
- 入力イベントの監視目的をアプリ内または README で明示すること。
- 配布時は署名・公証を行うことを推奨する。

### NFR-005 保守性

- 汎用キーマッパー化を避け、状態遷移と入力切替の責務を小さく分離すること。
- イベント処理コールバックではメモリ確保、重いログ、UI 更新、同期 I/O を避けること。

## 7. 言語・技術選定レビュー

### 7.1 Objective-C 仮説の評価

Objective-C は妥当な候補である。理由は以下。

- `CGEventTap`、`ApplicationServices`、`AppKit` など macOS の C / Objective-C API と相性が良い。
- イベントタップの callback は C 関数として実装でき、Swift よりランタイム境界やクロージャ捕捉を意識しやすい。
- 最小構成の常駐アプリを作りやすい。

ただし、「Objective-C だから syscall が最速」という見方は少し粗い。今回の主経路は直接 syscall を叩くより、CoreGraphics / ApplicationServices / Text Input Source Services などの公開フレームワークを呼ぶ設計になる。速度差は言語そのものより、event tap の位置、callback 内処理量、入力ソース切替方式、ログ量、権限状態の影響が大きい。

### 7.2 Swift の評価

Swift でも同じ CoreGraphics / AppKit API を呼べるため、実用上の体感差は小さい可能性が高い。

Swift の利点:

- 現代の macOS アプリ開発で標準的。
- SwiftUI / AppKit UI を作りやすい。
- 型安全で設定や状態管理を書きやすい。

Swift の懸念:

- 低レベル callback での所有権、ブリッジ、クロージャ扱いに注意が必要。
- 最小レイテンシを追う場合、Objective-C / C より余計な抽象を入れやすい。

### 7.3 C / Objective-C 混在の評価

最速・最小を狙うなら、イベント処理コアを C 関数と小さな struct に寄せ、アプリライフサイクルと設定を Objective-C で持つ構成が最も素直である。

推奨:

- MVP: Objective-C + C callback。
- 将来 UI を厚くする場合: Swift / SwiftUI の設定アプリ + C/Objective-C の常駐 helper も検討。

### 7.4 非推奨候補

- Electron / Node.js: 常駐キー処理のためには重く、今回の低レイテンシ目的と合わない。
- Python / Ruby: 配布・権限・常駐・低レイテンシの面で不利。
- DriverKit / HID レベルの system extension: 理論上低レイヤーに近いが、実装・配布・権限・保守コストが大きく、今回の要件には過剰。

## 8. 未確定事項・詰めるべき課題

### ISSUE-001 `英数` / `かな` の実現方式

入力ソースを直接切り替える方式と、JIS キーイベントを合成する方式のどちらを採用するか決める必要がある。

- 入力ソース切替方式:
  - 長所: 目的の状態へ直接移れる。
  - 短所: 利用者の IME 構成に依存し、入力ソース ID の検出・設定が必要。
- JIS キーイベント合成方式:
  - 長所: 物理 JIS キーの挙動に近い可能性がある。
  - 短所: アプリや IME によって受け取り方が異なる可能性があり、合成イベント由来の遅延や抑止設定も検証が必要。

推奨初期判断: MVP の前に両方式を最小実装で計測し、体感、p95 レイテンシ、IME 互換性を見て採用方式を決める。

### ISSUE-002 左右 Command の同時押し

左右 `Command` を重ねて押した場合、どちらか片方の release で発火するか、両方とも発火しないかを決める必要がある。

推奨初期仕様: 同時押しが発生したセッションでは両方とも発火しない。

### ISSUE-003 他 modifier との組み合わせ

`Command + Shift` のように文字キーを押さない組み合わせを単押し扱いにするか決める必要がある。

推奨初期仕様: `Command` 以外の modifier が押された時点で単押し候補をキャンセルする。

### ISSUE-004 長押し

`Command` を長押しして release した場合に単押し扱いするか、長押しは無視するかを決める必要がある。

推奨初期仕様: 長押しでも他キーがなければ単押し扱い。ただし誤発火が気になる場合、最大押下時間を設定可能にする。

### ISSUE-005 入力中の未確定文字

日本語変換中の未確定文字がある状態で `英数` を実行した場合の期待動作を決める必要がある。

推奨初期仕様: macOS / IME の標準挙動に任せ、アプリ側では確定・キャンセル操作を行わない。

### ISSUE-006 対象 macOS バージョン

サポートする macOS の下限を決める必要がある。

推奨初期仕様: 現行開発環境で無理なく検証できるバージョンを下限とし、古い OS への対応は後回しにする。

## 9. 受け入れ条件

- 左 `Command` 単押しで `英数` 相当の状態になる。
- 右 `Command` 単押しで `かな` 相当の状態になる。
- `Command + C`、`Command + V`、`Command + Tab`、`Command + Space` が通常どおり動作する。
- 左右 `Command` 同時押しで誤発火しない。
- 権限不足時に利用者が原因を理解できる。
- デバッグログで release から入力切替要求までの内部処理時間を確認できる。
- Karabiner-Elements と同一条件で比較できるベンチマーク手順がある。

## 10. 参照 API

- Apple Developer Documentation: `CGEvent` / Quartz event tap
  - https://developer.apple.com/documentation/coregraphics/cgevent
- Apple Developer Documentation: `CGEventTapCreate`
  - https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate%28tap%3Aplace%3Aoptions%3Aeventsofinterest%3Acallback%3Auserinfo%3A%29
- Apple Developer Documentation: `NSEvent.addGlobalMonitorForEvents`
  - https://developer.apple.com/documentation/appkit/nsevent/addglobalmonitorforevents%28matching%3Ahandler%3A%29
- Apple Developer Documentation: `NSTextInputContext.keyboardInputSources`
  - https://developer.apple.com/documentation/appkit/nstextinputcontext/keyboardinputsources
- Apple Developer Documentation: `NSTextInputContext.selectedKeyboardInputSource`
  - https://developer.apple.com/documentation/appkit/nstextinputcontext/selectedkeyboardinputsource
