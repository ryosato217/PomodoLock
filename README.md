<p align="center">
  <img src="design/icon-1024.png" width="160" alt="PomodoLock icon">
</p>

<h1 align="center">PomodoLock</h1>

<p align="center">
  休憩の時間になったら、Mac の画面を止めるポモドーロタイマー<br>
  A Pomodoro timer for macOS that locks your screen when it's time to take a break.
</p>

<p align="center">
  <img src="docs/images/break-overlay.png" width="720" alt="休憩中は全画面が暗くなり、残り時間が表示される">
</p>

---

## なぜ作ったか

通知音や Apple Watch の振動だけだと、集中しているときほど気づかずに作業を続けてしまいます。
PomodoLock は作業時間が終わると、**すべてのディスプレイを暗くして、休憩が終わるまで Mac を操作できなくします**。
休憩を「意志」ではなく「仕組み」で取るためのアプリです。

## 使い方

### 1. メニューバーから始める

PomodoLock はメニューバーに常駐します。残り時間・終了時刻・作業名がいつも見えます。

<img src="docs/images/menubar.png" width="210" alt="メニューバーの表示（残り時間・終了時刻・作業名）">

丸いアイコンを押すとメニューが開きます。作業の開始・一時停止、今日の予定、MTG などはここから操作します。

<img src="docs/images/menu.png" width="290" alt="メニュー">

### 2. 作業名を入れて開始

「作業を開始…」または `⌥⌘P` で入力欄が開きます。作業名は空のままでも始められます。
前に使った作業名が下に並ぶので、`↑` `↓` で選んで `Enter` で開始します。

<img src="docs/images/task-entry.png" width="440" alt="作業名の入力欄">

### 3. 休憩になると画面が止まる

休憩に入る 30 秒前に画面右上へ通知が出て、10 秒前からは画面中央で残り秒数を数えます。
0 になると、すべてのディスプレイが暗くなり、休憩の残り時間が出ます。

<img src="docs/images/break-countdown.gif" width="720" alt="右上の通知と中央のカウントダウンのあと、画面が暗くなって休憩に入る">

後ろの画面はぼかしてあり、読めません。どうしても必要なときは「休憩をスキップ…」から、確認をはさんで抜けられます。

### 4. 休憩が終わったら、次を始めるか選ぶ

休憩が終わると、暗い画面が中央のカードに縮みます。「作業を開始」を押すまで、次の作業は始まりません。

<img src="docs/images/break-end.gif" width="720" alt="休憩が終わると暗い画面が中央のカードに縮み、「作業を開始」を押すと次の作業が始まる">

### 5. 今日の予定を入れておく

メニューの「今日の予定…」で、MTG の時間帯・終業時刻・今日だけの目標回数を登録できます。
登録した予定をもとに「あと何回できるか」「何時に終わるか」を表示し、MTG の時刻になると自動で MTG モードに入ります。

<img src="docs/images/today-plan.png" width="400" alt="今日の予定の画面">

AI ツールに「今日は 19 時まで。カレンダーの MTG も入れておいて」と頼んで、登録してもらうこともできます（[AI ツールから使う](#ai-ツールから使う)）。

## できること

- 作業時間が終わると全画面を暗くし、後ろの画面もぼかして読めなくする
- 休憩の残り時間を大きく表示する。スキップもできるが、「本当に休憩を終了しますか？」と確認する。
  確認ボタンは 1.5 秒たつまで押せないので、連打や Enter での誤スキップを防げる
- 休憩が終わると、暗い画面が中央のカードに縮み、「次の作業を始めますか？」と表示して待つ。押すまで次の作業は始まらない
  - 設定かメニューで「休憩後に自動で再開」をオンにすると、確認なしで次の作業が始まる。
    ただし、目標を達成した後と、休憩が終わってから 1 分以上たって気づいたときは自動で始めない
- 1日の目標回数に届くと全画面で知らせる。「今日はここまで」か「さらに続ける」を選べる
- MTG モードにすると、会議中はタイマーも休憩画面も止まる（手動 / 30 / 60 / 90 分）
- メニューの「今日の予定…」で、今日の予定を決められる
  - MTG の時間帯を登録すると、開始時刻に自動で MTG モードに入る。休憩の全画面ロック中でも解除する。MTG が終わると「次の作業を始めますか？」を表示する
  - 終業時刻（今日は何時まで）を決めると、その時刻までに終わる回数で予定を立てる。時刻になったら今日を終える。作業中ならその作業が終わってから終える（その作業も1回に数える）
  - 今日だけの目標回数を決められる。翌日は設定の値に戻る
  - 予定をもとに「あと何回できるか」「何時に終わるか」を表示する。作業が MTG や終業にぶつかるときは、開始前に知らせる
- 「今日をリセット」で、目標回数を途中でやり直せる
- AI ツールやターミナルから操作できる。Claude Code・Codex・Cursor などに「13 時から 14 時は MTG」「今日は 18 時まで」と頼める（[AI ツールから使う](#ai-ツールから使う)）
- メニューバーに残り時間（`mm:ss`）をいつも表示し、状態ごとに色を変える
- 残り時間の右に終了時刻を表示する（24 時間表記。日本語表示では `(~14:25)`、英語表示では `→ 14:25`）。表示するかどうかはメニューからワンクリックで切り替えられる
- 作業名は入れたいときだけ入れればよい。入れるとメニューバーにも表示する
- スリープ中や画面を閉じている間も時間は進む。復帰したときに作業が終わっていれば休憩に入る
- 休憩に入る前に知らせる。30 秒前に画面右上へ通知を出し、10 秒前からは画面中央で残り秒数を数える。どちらの秒数も設定で変えられ、0 にするとオフになる
- 作業・休憩の終わりに通知音を鳴らす。オン / オフはメニューからワンクリックで切り替えられる
- 表示を日本語 / English で切り替えられる

### メニューバーの表示

| 表示 | 状態 |
|---|---|
| 赤い丸 | 作業中 |
| 緑の丸 | 休憩中 |
| 橙の丸 | 開始待ち |
| 青の丸 | MTG 中 |
| 灰の丸 | 停止中・今日は終了 |
| 縦棒2本 | 一時停止中（色は止めているフェーズの色） |

### ショートカット（設定で変更可）

| キー | 動作 |
|---|---|
| `⌥⌘P` | 作業名を入力して開始（作業中は作業名の変更） |
| `⌃⌥⌘M` | MTG 開始 / 終了 |
| 未設定 | 一時停止 / 再開 |

作業名の入力欄では、`↑` `↓` で履歴を選び、`Enter` で確定し、`Esc` で閉じます。空欄のまま `Enter` を押すと、作業名なしで始まります。

## 設定

メニューの「設定…」で開きます。項目はタブに分かれていて、窓の高さは選んだタブの中身に合わせて変わります。

| タブ | 設定できること |
|---|---|
| 一般 | 表示言語、通知音、ログイン時に起動、メニューバーの終了時刻・秒表示 |
| タイマー | 作業・短い休憩・長い休憩の長さ、長い休憩の間隔、1日の目標回数、休憩後の自動再開、休憩前の通知とカウントダウンの秒数 |
| ショートカット | 作業名を入力して開始、一時停止 / 再開、MTG 開始 / 終了 |
| AI 連携 | AI からの休憩スキップの許可（既定はオフ）、AI ツールへの追加 |

<table>
  <tr>
    <td><img src="docs/images/settings-timer.png" width="400" alt="設定：タイマー"></td>
    <td><img src="docs/images/settings-general.png" width="400" alt="設定：一般"></td>
  </tr>
</table>

タイマーのタブでは、設定した回数をこなすと合計で何時間かかり、今から始めると何時に終わるかも見られます。

## 動作環境

- macOS 14 Sonoma 以降（Apple Silicon / Intel）
- ビルドには Swift 6.1 以上を含む Xcode（16.3 以降）が必要です

## インストール（ソースからビルド）

現時点では署名・公証済みの配布物はありません。Xcode でビルドしてください。

```bash
brew install xcodegen
git clone https://github.com/ryosato217/PomodoLock.git
cd PomodoLock
xcodegen generate
xcodebuild -project PomodoLock.xcodeproj -scheme PomodoLock -configuration Release -derivedDataPath build build
cp -R build/Build/Products/Release/PomodoLock.app /Applications/
```

初回起動後、メニューバーの丸アイコンから「設定…」を開き、「ログイン時に起動」をオンにしておくと便利です。

## AI ツールから使う

Claude Code・Codex・Claude Desktop・Cursor などの AI ツールやターミナルから、状態の確認・作業の開始・MTG や終業時刻の登録・設定の変更ができます。
「13 時から 14 時は MTG だから止めておいて」「今日は 18 時まで。あと何回できる？」のように頼めます。
AI ツールとは MCP（Model Context Protocol）でつながります。

たとえば Claude Code に「今日は 19 時ごろで終了したい。タイマー動かして。カレンダーの予定も確認して」と頼むと、
Claude Code はカレンダーにある自分の MTG を PomodoLock に登録し、終業時刻を決めてから作業を始めます。

### 追加のしかた

設定画面の「AI 連携」タブから、使うツールに合わせて追加します。

<img src="docs/images/settings-ai.png" width="400" alt="設定：AI 連携">

- Claude Code：「追加コマンドをコピー」を押し、ターミナルに貼り付けて実行します。すべてのプロジェクトで使えるように登録されます
- Codex：「追加コマンドをコピー」を押し、ターミナルに貼り付けて実行します。Codex の CLI・デスクトップアプリ・IDE 拡張は同じ設定（`~/.codex/config.toml`）を使うので、どれからでも使えます
- Claude Desktop：「追加する」を押すと、ダウンロードフォルダに `PomodoLock.mcpb` ができて開きます。Claude Desktop の画面で「インストール」を押します（`.mcpb` に対応した Claude Desktop が必要です。古い版では開けません）
- Cursor・VS Code など（`mcpServers` 形式の設定ファイルを使うツール）：「設定をコピー」を押し、設定ファイル（Cursor は `~/.cursor/mcp.json`）に貼り付けます
- ターミナル：「pomodolock をインストール」を押すと `~/.local/bin/pomodolock` が使えるようになります（`~/.local/bin` に PATH を通してください）

追加したあと、AI ツールを起動し直すと使えるようになります。

どの方法も、アプリに同梱した `PomodoLock.app/Contents/Helpers/pomodolock` を呼びます。アプリを更新しても追加し直す必要はありませんが、アプリを別の場所に移したときは追加し直してください。
ChatGPT は Mac 上の MCP サーバーにつなげないため対象外です。

VS Code はコマンドでも追加できます。

```bash
code --add-mcp '{"name":"pomodolock","command":"/Applications/PomodoLock.app/Contents/Helpers/pomodolock","args":["mcp"]}'
```

#### 確認の出し方を変える

PomodoLock の機能は、状態を読むだけのもの（`get_status`・`get_plan`・`get_settings`）と、状態を変えるものに分かれています。
読むだけの機能は確認なしで動かし、状態を変える機能は毎回確認するようにしておくと安心です。

- Codex：`~/.codex/config.toml` の `[mcp_servers.pomodolock]` に `default_tools_approval_mode = "writes"` を足します
- Claude Code：許可を求められたときに「今後は確認しない」を選ぶと、その機能は次から確認なしになります

### AI からできること

- 状態と今日の見通し（いつ作業・休憩・MTG になるか、あと何回できるか）の確認
- 作業の開始・一時停止・再開・中止、作業名の変更
- MTG の予定の登録・削除、今すぐ MTG に入る・終える
- 終業時刻、今日だけの目標回数、今日はここまで、今日のリセット
- 設定の変更（作業・休憩の長さ、目標回数、自動再開、通知音、表示、言語）

休憩のスキップは、既定では AI からの依頼を断ります。休憩中に「作業を開始」「MTG に入る」を頼まれた場合も同じです。
設定「AI 連携」の「AI からの休憩スキップを許可」をオンにしたときだけ実行します。

これは AI が休憩をうっかり飛ばさないための仕組みで、AI を締め出すためのものではありません。
休憩中でも「今日はここまで」「今日のリセット」「MTG の登録」「終業時刻の変更」などを頼めば、その結果として休憩は終わります。

AI やコマンドが状態や設定を変えると、画面の右上に数秒だけお知らせが出ます。アプリが起動していないときは、コマンドがアプリを裏で起動します。

<img src="docs/images/ai-toast.png" width="330" alt="外部から操作されたときのお知らせ">

### ターミナルから使う

```bash
pomodolock status                              # 今の状態
pomodolock plan                                # 今日の見通し
pomodolock start 資料づくり                     # 作業を開始
pomodolock schedule add 13:00-14:00 --title 定例  # MTG を登録
pomodolock day until 18:00                     # 終業時刻
pomodolock settings set focusMinutes=50        # 設定を変更
```

`--json` を付けると JSON で返します。コマンドの一覧は `pomodolock help` で確認できます。

## 安全性とプライバシー

- **PomodoLock 自身はネットワーク通信を一切しません**。解析・広告・クラッシュ送信もありません
- ただし AI 連携を使うと、作業名・MTG のタイトル・予定・設定などを AI ツールに渡します。AI ツールは受け取った内容を、その AI のサービス（外部のサーバー）に送ることがあります。知られたくない内容は作業名や MTG のタイトルに書かないでください
- 特別な権限（アクセシビリティ、画面収録、フルディスクアクセス等）を要求しません
- 保存するのはローカルの設定と作業記録だけです
  - 設定・タイマー状態：`~/Library/Preferences/com.ryosato.pomodolock.plist`
  - 完了した作業の記録：`~/Library/Application Support/PomodoLock/sessions.json`
- PomodoLock と AI ツール・コマンドの間のやり取りは、Mac の中だけで完結する Unix ドメインソケット（`~/Library/Application Support/PomodoLock/control.sock`、権限 `0600`）で行います。同じユーザーのプロセスからの接続しか受け付けません
- AI ツール・コマンドから届いた数値は、アプリ側で範囲を確かめ、範囲外なら断ります（設定は設定画面と同じ範囲、今日の目標は 1〜30 回、MTG モードの長さは 1〜1440 分）
- 画面ロックは「休憩を促す」ためのもので、セキュリティ用のロックではありません
  - 休憩画面には常にスキップボタンがあります（確認つき）
  - 万一アプリが固まっても `⌥⌘Esc`（強制終了）と電源ボタンの長押しは塞いでいないので、Mac を取り戻せます
  - 休憩中はアプリの終了を止めるため、メニューからのログアウト・再起動・シャットダウンが止まることがあります。そのときは休憩をスキップしてから操作してください

## 技術仕様

### 構成

```text
App/                      メニューバーアプリ本体（SwiftUI + AppKit）
  PomodoroApp.swift       エントリポイント、ショートカット登録
  AppModel.swift          状態の保持・保存、タイマー駆動、イベント配信
  StatusBarController     メニューバー表示とメニュー（NSStatusItem）
  BreakOverlay*           全画面オーバーレイと操作ロック
  TaskEntryPanel.swift    作業名入力パネル
  SettingsView.swift      設定画面（一般・タイマー・ショートカット・AI 連携のタブ）
  Localization.swift      日英切り替え
  ControlServer.swift     AI ツール・コマンドからのリクエストを受けるソケット
  ControlHandler.swift    リクエストをアプリの操作に変換
  AIIntegration.swift     設定画面「AI 連携」の処理（コマンドのインストール、追加コマンド、.mcpb の作成）
  ToastController.swift   外部から操作されたときの右上のお知らせ
  BreakCountdownController.swift  休憩前の通知とカウントダウン
CLI/                      pomodolock コマンド（アプリに同梱。CLI と MCP サーバーを兼ねる）
Packages/PomodoroCore/    端末非依存のロジック（Swift Package、単体テストつき）
  PomodoroCore            タイマー・今日の予定
  PomodoLockControl       アプリとのやり取りの取り決め、ソケットのクライアント、CLI・MCP サーバー
project.yml               XcodeGen のプロジェクト定義
```

### タイマーの考え方

- 状態は「残り秒数」ではなく **終了時刻（`endsAt`）** で持ちます。残り時間は常に `endsAt - 現在時刻` で計算するため、スリープを挟んでもずれません
- 状態遷移は `PomodoroCore/TimerEngine` に集約しています

```text
idle ─▶ focus ─▶ shortBreak / longBreak ─▶ awaitingFocus ─▶ focus …
          │                                       ▲
          └──────────▶ meeting ───────────────────┘
どの状態からでも ─▶ dayEnded（今日はここまで）/ resetDay（回数を0に）
```

- 作業中に MTG に入った場合、その作業は回数に数えません
- 日付が変わると回数はリセットされます（タイマー動作中は終わるまで待つ）

### 画面ロックの仕組み

- 各ディスプレイに `.screenSaver` レベルのボーダーレス `NSPanel` を出し、全 Space に表示します
- macOS 14 以降は他アプリからの強制的なアクティブ化が拒否されるため、`nonactivatingPanel` でキー入力を受け取ります（Spotlight と同じ方式）
- `⌘Tab` などで別アプリがアクティブになると、すぐにキー入力を取り戻します
- アプリがアクティブなときは `NSApp.presentationOptions` で Dock・メニューバー・アプリ切り替えも無効化します
- 背景は `NSVisualEffectView`（behind-window）でぼかしています

### リソース使用量（実測・Apple Silicon、Release ビルド）

| 状態 | CPU | メモリ |
|---|---|---|
| 待機中 | 0.0% | 約 20 MB |
| 作業中（秒表示） | 約 1% | 約 21 MB |
| 作業中（分表示） | 0.0% | 約 20 MB |
| 休憩画面表示中 | 約 1〜2% | 約 30 MB |

- 1 秒タイマーはカウントダウン中だけ動かし、待機・一時停止・手動 MTG 中は止めています
- メニューバーは表示内容が変わったときだけ描き直します
- 作業中の CPU のほとんどは、macOS がメニューバーの文字を描き直すコストです。設定で秒表示をオフにすると 1 分に 1 回になります
- AI 連携のソケットと MCP サーバーは、接続やリクエストが来たときだけ動きます。待ち受け中の CPU は 0% です

### テスト

```bash
cd Packages/PomodoroCore && swift test
```

Debug ビルドはバンドル ID が `com.ryosato.pomodolock.dev` になり、設定・作業記録・ソケットも
`~/Library/Application Support/PomodoLock-com.ryosato.pomodolock.dev/` に分かれます。
本番のアプリを入れたままでも、データを混ぜずに試せます。

### 依存ライブラリ

- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts)（MIT）：グローバルショートカットの登録と設定 UI

## このリポジトリについて

自分用に作ったアプリを、そのまま公開しています。

- 署名・公証済みの配布物はありません。使う場合は「インストール（ソースからビルド）」の手順で、ご自身の Mac でビルドしてください
- Issue や Pull Request には対応できないことがあります
- 改造したい方は Fork して、自由に作り変えてください

## ライセンス

[MIT License](LICENSE)
