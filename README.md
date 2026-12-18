# iphonemic

Mac のメニューバーから、音声の入力デバイス(マイク)を切り替えるだけのアプリ。
iPhone を連係カメラのマイクとして MacBook / Mac mini で使うときに、すばやく切り替えるために作った。

![メニューバーのアイコン](docs/icon.png)

## 使い方

| 操作 | 結果 |
|---|---|
| メニューバーのアイコンをクリック | マイクの一覧が開く。使用中のものにチェックが付く |
| 一覧からマイクを選ぶ | そのマイクに切り替わる |
| `⌃⌥M`(Control + Option + M) | 次のマイクに切り替わる。2台なら押すたびに入れ替わる |
| アイコンにマウスを載せる | 使用中のマイクの名前が出る |
| メニューの「終了」 | アプリを終了する |

アイコンの見分け方:

- 緑のバッジに iPhone の形 … iPhone のマイクを使用中
- マイクの形 … それ以外のマイクを使用中

切り替えに失敗したとき(iPhone が近くにない等)は警告音が鳴り、元のマイクのままになる。

iPhone が一覧に出ないときは、iPhone と Mac が同じ Apple Account でサインインし、
Wi-Fi と Bluetooth がオンで、iPhone の 設定 → 一般 → AirPlay と連係 → 連係カメラ がオンになっているかを確かめる。

## 導入

必要なもの: Apple シリコンの Mac、macOS 14 以降、Command Line Tools(`xcode-select --install`)。Xcode 本体は要らない。

```bash
git clone git@github.com:seidaiegoshi/iphonemic.git && cd iphonemic
```

```bash
./build.sh && cp -R build/iphonemic.app /Applications/ && open /Applications/iphonemic.app
```

Mac の起動時に自動で立ち上げるには、システム設定 → 一般 → ログイン項目と機能拡張 の「ログイン時に開く」に iphonemic を追加する。

更新するときは、メニューの「終了」で止めてから、もう一度上のビルドのコマンドを実行する。

## 安全面

- マイクの音は扱わない。変えるのは「どのマイクを使うか」という macOS の設定だけなので、マイクやアクセシビリティの許可は求めない
- 通信しない。ファイルの読み書きもしない
- 外部のライブラリを使わない(macOS 標準の AppKit / CoreAudio / Carbon のみ)
- 配布用の署名はしていない。自分の Mac でビルドして使う前提

## 構成

- `main.swift` … アプリ本体
- `Info.plist` … Dock に出さずメニューバーだけに常駐させる設定
- `build.sh` … `build/iphonemic.app` を作る
