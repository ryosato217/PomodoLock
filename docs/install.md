# PomodoLock の入れ方

PomodoLock は Apple の有料の開発者登録（公証）をしていないため、初めて開くときだけ警告が出ます。
下の手順で一度開けば、2回目からは普通に開けます。（macOS 27 で確認）

## 1. ダウンロードする

[Releases](https://github.com/ryosato217/PomodoLock/releases/latest) のページを開き、「Assets」にある `PomodoLock-<版>.dmg` をクリックします。

## 2. Applications フォルダに入れる

ダウンロードした dmg を開くと、PomodoLock と Applications フォルダが並んだ画面が出ます。
PomodoLock のアイコンを Applications フォルダの上にドラッグします。

<img src="images/install-02-dmg.png" width="560" alt="dmg の画面。PomodoLock を Applications へドラッグする">

入れ終わったら、dmg の画面は閉じてかまいません。

## 3. 一度開いて、警告を閉じる

Applications フォルダの PomodoLock をダブルクリックします。
「“PomodoLock.app”は開いていません」と出るので、**「完了」を押します**。「ゴミ箱に入れる」は押さないでください。

<img src="images/install-01-dialog.png" width="300" alt="「PomodoLock.app は開いていません」の画面。「完了」を押す">

## 4. システム設定で「このまま開く」を押す

1. 画面左上の Apple メニュー →「システム設定」を開きます
2. 左の一覧から「プライバシーとセキュリティ」を選びます
3. 右側を一番下までスクロールし、「セキュリティ」の欄にある「お使いの Mac を保護するために “PomodoLock.app” がブロックされました。」の横の **「このまま開く」** を押します

<img src="images/install-03-settings.png" width="757" alt="プライバシーとセキュリティの一番下。「このまま開く」を押す">

4. 「“PomodoLock.app”を開きますか？」と出るので、**「このまま開く」** を押します（Mac のパスワードを聞かれたら入れます）

<img src="images/install-04-confirm.png" width="290" alt="「PomodoLock.app を開きますか？」の画面。「このまま開く」を押す">

「このまま開く」が出ていないときは、PomodoLock が Applications フォルダに入っているかを確かめてから、手順 3 からやり直してください。

## 5. 起動したら

メニューバー（画面右上）に PomodoLock のアイコンが出ます。
「設定…」の「ログイン時に起動」をオンにしておくと、Mac を起動するたびに自動で立ち上がります。

## うまくいかないとき

ターミナルが使える場合は、次のコマンドで警告を出さずに開けるようになります。

```bash
xattr -dr com.apple.quarantine /Applications/PomodoLock.app
```
