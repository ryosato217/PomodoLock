<p align="center">
  <img src="design/icon-1024.png" width="160" alt="PomodoLock icon">
</p>

<h1 align="center">PomodoLock</h1>

<p align="center">
  休憩時間になったら Mac の画面をロックするポモドーロタイマー<br>
  A Pomodoro timer for macOS that locks your screen when it's time to take a break.
</p>

<p align="center">
  <img src="docs/images/break-overlay.png" width="720" alt="休憩中は全画面が暗くなり、残り時間が表示される">
</p>

---

## なぜ作ったか

通知音や Apple Watch の振動だけだと、集中しているときほど気づかずに作業を続けてしまいがちです。
PomodoLock は作業時間が終わると、**すべてのディスプレイを暗くして、休憩が終わるまで Mac を操作できなくします**。
強制的に手を止めて休憩を取るためのアプリです。

## 使い方

### 1. メニューバーから始める

メニューバーに常駐し、残り時間・終了時刻・作業名を常に表示します。

<img src="docs/images/menubar.png" width="210" alt="メニューバーの表示（残り時間・終了時刻・作業名）">

丸いアイコンをクリックするとメニューが開き、作業の開始・一時停止、今日の予定、MTG モードなどを操作できます。

<img src="docs/images/menu.png" width="290" alt="メニュー">

### 2. 作業名を入れて開始

「作業を開始…」または `⌥⌘P` で入力欄が開きます。作業名は空のままでも開始できます。
過去に使った作業名が下に並ぶので、`↑` `↓` で選んで `Enter` で開始します。

<img src="docs/images/task-entry.png" width="440" alt="作業名の入力欄">

### 3. 休憩になると画面が止まる

休憩に入る 30 秒前に画面右上へ通知が出て、10 秒前からは画面中央にカウントダウンが表示されます。
0 になるとすべてのディスプレイが暗くなり、休憩の残り時間が表示されます。

<img src="docs/images/break-countdown.gif" width="720" alt="右上の通知と中央のカウントダウンのあと、画面が暗くなって休憩に入る">

背面の画面はぼかされて読めません。どうしても必要なときは「休憩をスキップ…」から確認を挟んで抜けられます。

### 4. 休憩が終わったら、次を始めるか選ぶ

休憩が終わると、暗い画面が中央のカードに縮みます。「作業を開始」を押すまで次の作業は始まりません。

<img src="docs/images/break-end.gif" width="720" alt="休憩が終わると暗い画面が中央のカードに縮み、「作業を開始」を押すと次の作業が始まる">

### 5. 今日の予定を入れておく

メニューの「今日の予定…」から、MTG の時間帯・終業時刻・今日だけの目標回数を登録できます。
登録した予定をもとに「あと何回できるか」「何時に終わるか」を表示し、MTG の時刻になると自動で MTG モードに入ります。

<img src="docs/images/today-plan.png" width="400" alt="今日の予定の画面">

AI ツールに「今日は 19 時まで。カレンダーの MTG も入れておいて」のように頼んで登録することもできます（[AI ツールから使う](#ai-ツールから使う)）。

## できること

- 作業時間が終わると全画面を暗くし、背面の画面もぼかして読めなくする
- 休憩の残り時間を大きく表示する。スキップも可能だが、「本当に休憩を終了しますか？」の確認が入る。
  確認ボタンは 1.5 秒経過するまで押せないため、連打や Enter での誤スキップを防げる
- 休憩が終わると暗い画面が中央のカードに縮み、「次の作業を始めますか？」と表示して待機する。押すまで次の作業は始まらない
  - 設定かメニューで「休憩後に自動で再開」をオンにすると、確認なしで次の作業が始まる。
    ただし、目標回数を達成した後と、休憩終了から 1 分以上たって気づいたときは自動で始めない
- 1日の目標回数に達すると全画面で通知する。「今日はここまで」か「さらに続ける」を選べる
- MTG モードにすると、会議中はタイマーも休憩画面も停止する（手動 / 30 / 60 / 90 分）
- メニューの「今日の予定…」から当日の予定を設定できる
  - MTG の時間帯を登録すると、開始時刻に自動で MTG モードに入る。休憩の全画面ロック中でも解除される。MTG が終わると「次の作業を始めますか？」が表示される
  - 終業時刻（今日は何時まで）を設定すると、その時刻までに終わる回数で見積もりを立てる。時刻になると今日を終了する。作業中ならその作業が終わってから終了する（その作業も 1 回に数える）
  - 今日だけの目標回数を設定できる。翌日は設定画面の値に戻る
  - 予定をもとに「あと何回できるか」「何時に終わるか」を表示する。作業が MTG や終業時刻にぶつかる場合は開始前に知らせる
- 「今日をリセット」で目標回数を途中からやり直せる
- AI ツールやターミナルから操作できる。Claude Code・Codex・Cursor などに「13 時から 14 時は MTG」「今日は 18 時まで」と指示できる（[AI ツールから使う](#ai-ツールから使う)）
- メニューバーに残り時間（`mm:ss`）を常時表示し、状態ごとに色を変える
- 残り時間の右に終了時刻を表示する（24 時間表記。日本語表示では `(~14:25)`、英語表示では `→ 14:25`）。表示のオン / オフはメニューからワンクリックで切り替えられる
- 作業名は必要なときだけ入れればよい。入力するとメニューバーにも表示される
- スリープ中や画面を閉じている間もタイマーは進む。復帰時に作業が終わっていれば休憩に入る
- 休憩に入る前に予告する。30 秒前に画面右上へ通知を出し、10 秒前からは画面中央でカウントダウンする。どちらも設定で秒数を変更でき、0 にするとオフになる
- 作業・休憩の終了時に通知音を鳴らす。オン / オフはメニューからワンクリックで切り替えられる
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

作業名の入力欄では `↑` `↓` で履歴を選び、`Enter` で確定、`Esc` で閉じます。空欄のまま `Enter` を押すと作業名なしで開始します。

## 設定

メニューの「設定…」から開きます。項目はタブに分かれており、ウィンドウの高さは選んだタブの内容に合わせて変わります。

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

タイマーのタブでは、設定した回数をこなした場合の合計時間と、今から始めた場合の終了予定時刻も確認できます。

## 動作環境

- macOS 14 Sonoma 以降（Apple Silicon / Intel）
- ビルドには Swift 6.1 以上を含む Xcode（16.3 以降）が必要です

## インストール

1. [Releases](https://github.com/ryosato217/PomodoLock/releases/latest) から `PomodoLock-<版>.dmg` をダウンロードします
2. dmg を開き、PomodoLock を Applications フォルダにドラッグします
3. 初回だけ「Apple は検証できませんでした」と出ます。「システム設定 → プライバシーとセキュリティ」の「このまま開く」から開いてください（画面付きの手順：[docs/install.md](docs/install.md)）

この警告は、Apple の有料の開発者登録（公証）をしていないために出るものです。2回目からは普通に開けます。

初回起動後、メニューバーのアイコンから「設定…」を開いて「ログイン時に起動」をオンにしておくと便利です。

新しい版が出たことを知りたい場合は、GitHub の「Watch → Custom → Releases」を使ってください。PomodoLock 自身は更新を確認しません（通信をしないため）。

### ソースからビルドする

ビルドには Xcode と [XcodeGen](https://github.com/yonaskolb/XcodeGen) が必要です。

```bash
brew install xcodegen
git clone https://github.com/ryosato217/PomodoLock.git
cd PomodoLock
xcodegen generate
xcodebuild -project PomodoLock.xcodeproj -scheme PomodoLock -configuration Release -derivedDataPath build build
cp -R build/Build/Products/Release/PomodoLock.app /Applications/
```

## AI ツールから使う

Claude Code・Codex・Claude Desktop・Cursor などの AI ツールやターミナルから、状態の確認、作業の開始、MTG や終業時刻の登録、設定の変更ができます。
「13 時から 14 時は MTG だから止めておいて」「今日は 18 時まで。あと何回できる？」といった指示が可能です。
AI ツールとは MCP（Model Context Protocol）で接続します。

たとえば Claude Code に「今日は 19 時ごろで終了したい。タイマー動かして。カレンダーの予定も確認して」と頼むと、カレンダーにある MTG を PomodoLock に登録し、終業時刻を設定してから作業を開始します。

### 追加のしかた

設定画面の「AI 連携」タブから、使うツールに合わせて追加します。

<img src="docs/images/settings-ai.png" width="400" alt="設定：AI 連携">

- Claude Code：「追加コマンドをコピー」を押し、ターミナルに貼り付けて実行します。すべてのプロジェクトで使えるように登録されます
- Codex：「追加コマンドをコピー」を押し、ターミナルに貼り付けて実行します。Codex の CLI・デスクトップアプリ・IDE 拡張は共通の設定（`~/.codex/config.toml`）を参照するため、どれからでも使えます
- Claude Desktop：「追加する」を押すと、ダウンロードフォルダに `PomodoLock.mcpb` が生成されて開きます。Claude Desktop の画面で「インストール」を押します（`.mcpb` に対応した Claude Desktop が必要です。古いバージョンでは開けません）
- Cursor・VS Code など（`mcpServers` 形式の設定ファイルを使うツール）：「設定をコピー」を押し、設定ファイル（Cursor は `~/.cursor/mcp.json`）に貼り付けます
- ターミナル：「pomodolock をインストール」を押すと `~/.local/bin/pomodolock` が使えるようになります（`~/.local/bin` に PATH を通してください）

追加後、AI ツールを再起動すると使えるようになります。

どの方法でも、アプリに同梱された `PomodoLock.app/Contents/Helpers/pomodolock` を呼び出します。アプリを更新しても再設定は不要ですが、アプリの配置場所を変えたときは追加し直してください。
ChatGPT は Mac 上のローカル MCP サーバーに接続できないため対象外です。

VS Code はコマンドでも追加できます。

```bash
code --add-mcp '{"name":"pomodolock","command":"/Applications/PomodoLock.app/Contents/Helpers/pomodolock","args":["mcp"]}'
```

#### 確認の出し方を変える

PomodoLock のツールは、状態を読むだけのもの（`get_status`・`get_plan`・`get_settings`）と、状態を変更するものに分かれています。
読み取り専用は確認なしで許可し、変更を伴う操作だけ毎回確認する運用にしておくと安心です。

- Codex：`~/.codex/config.toml` の `[mcp_servers.pomodolock]` に `default_tools_approval_mode = "writes"` を追記します
- Claude Code：許可を求められたときに「今後は確認しない」を選ぶと、そのツールは次回以降確認なしで実行されます

### AI からできること

- 状態と今日の見通し（いつ作業・休憩・MTG になるか、あと何回できるか）の確認
- 作業の開始・一時停止・再開・中止、作業名の変更
- MTG の予定の登録・削除、今すぐ MTG に入る・終える
- 終業時刻、今日だけの目標回数、今日はここまで、今日のリセット
- 設定の変更（作業・休憩の長さ、目標回数、自動再開、通知音、表示、言語）

休憩のスキップは、既定では AI からの依頼を拒否します。休憩中に「作業を開始」「MTG に入る」を指示された場合も同様です。
設定の「AI 連携」で「AI からの休憩スキップを許可」をオンにしたときだけ実行されます。

AI が意図せず休憩を飛ばしてしまうのを防ぐための挙動で、AI からの操作を締め出すものではありません。
休憩中でも「今日はここまで」「今日のリセット」「MTG の登録」「終業時刻の変更」などの操作は受け付けるため、その結果として休憩は終わります。

AI やコマンドから状態や設定が変更されると、画面右上に数秒間通知が出ます。アプリが起動していない場合は、コマンド側からバックグラウンドで起動します。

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

`--json` を付けると JSON で出力します。コマンド一覧は `pomodolock help` で確認できます。

## 安全性とプライバシー

- **PomodoLock 自身はネットワーク通信を一切しません**。解析・広告・クラッシュ送信もありません
- ただし AI 連携を使う場合、作業名・MTG のタイトル・予定・設定などを AI ツールに渡します。AI ツールは受け取った内容を外部のサービスに送信することがあるため、外部に出したくない内容は作業名や MTG のタイトルに書かないでください
- 特別な権限（アクセシビリティ、画面収録、フルディスクアクセス等）は要求しません
- 保存するのはローカルの設定と作業記録のみです
  - 設定・タイマー状態：`~/Library/Preferences/com.ryosato.pomodolock.plist`
  - 完了した作業の記録：`~/Library/Application Support/PomodoLock/sessions.json`
- PomodoLock と AI ツール・コマンド間の通信は、ローカルで完結する Unix ドメインソケット（`~/Library/Application Support/PomodoLock/control.sock`、権限 `0600`）で行います。同一ユーザーのプロセスからの接続のみ受け付けます
- AI ツール・コマンドから受け取った数値はアプリ側で範囲チェックを行い、範囲外の場合は拒否します（設定は設定画面と同じ範囲、今日の目標は 1〜30 回、MTG モードの長さは 1〜1440 分）
- 画面ロックは休憩を促すためのもので、セキュリティ用途のロックではありません
  - 休憩画面には常にスキップボタンがあります（確認付き）
  - 万一アプリが固まっても `⌥⌘Esc`（強制終了）と電源ボタンの長押しは塞いでいないため、復帰できます
  - 休憩中はアプリの終了をブロックしているため、メニューからのログアウト・再起動・シャットダウンが止まることがあります。その場合は休憩をスキップしてから操作してください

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
- 日付が変わると回数はリセットされます（タイマー動作中は終了まで待ちます）

### 画面ロックの仕組み

- 各ディスプレイに `.screenSaver` レベルのボーダーレス `NSPanel` を出し、全 Space に表示します
- macOS 14 以降は他アプリからの強制的なアクティブ化が拒否されるため、`nonactivatingPanel` でキー入力を受け取ります（Spotlight と同じ方式）
- `⌘Tab` などで別アプリがアクティブになっても、すぐにキー入力を取り戻します
- アプリがアクティブな間は `NSApp.presentationOptions` で Dock・メニューバー・アプリ切り替えも無効化します
- 背景は `NSVisualEffectView`（behind-window）でぼかしています

### リソース使用量（実測・Apple Silicon、Release ビルド）

| 状態 | CPU | メモリ |
|---|---|---|
| 待機中 | 0.0% | 約 20 MB |
| 作業中（秒表示） | 約 1% | 約 21 MB |
| 作業中（分表示） | 0.0% | 約 20 MB |
| 休憩画面表示中 | 約 1〜2% | 約 30 MB |

- 1 秒タイマーはカウントダウン中のみ動かし、待機・一時停止・手動 MTG 中は止めています
- メニューバーは表示内容が変わったときだけ再描画します
- 作業中の CPU の大半は、macOS がメニューバーのテキストを再描画するコストです。設定で秒表示をオフにすると更新が 1 分に 1 回になります
- AI 連携のソケットと MCP サーバーは、接続やリクエストが来たときだけ動きます。待ち受け中の CPU は 0% です

### テスト

```bash
cd Packages/PomodoroCore && swift test
```

Debug ビルドは「PomodoLock Dev」（アイコンに DEV の帯、バンドル ID `com.ryosato.pomodolock.dev`）になり、設定・作業記録・ソケットも
`~/Library/Application Support/PomodoLock-com.ryosato.pomodolock.dev/` に分かれます。
本番用のアプリを入れたままでも、データを混ぜずに同時に試せます。

変更履歴は [CHANGELOG.md](CHANGELOG.md) にあります。

### 依存ライブラリ

- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts)（MIT）：グローバルショートカットの登録と設定 UI

## このリポジトリについて

自分用に作ったアプリをそのまま公開しています。

- 配布物は Apple の公証を受けていません（ad-hoc 署名）。初回の開き方は [docs/install.md](docs/install.md) を見てください
- 不具合の報告や要望は [Issue](https://github.com/ryosato217/PomodoLock/issues) で受け付けています。ただし、返事や対応は約束できません
- 改造したい場合は Fork して自由に作り変えてください

## ライセンス

[MIT License](LICENSE)
