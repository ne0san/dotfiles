# dotfiles
dotfiles fot my mac

## TODO / 手動設定が必要な項目

### git/jjのユーザー名とメールアドレスの設定
`make git-identity` を実行して、名前とメールアドレスを入力する。
以下の2ファイルが作られ、git/jjが実行時にここからユーザー情報を読む（リポジトリには含まれない）。
- `~/.config/git/identity`
- `~/.config/jj/conf.d/identity.toml`

### cachixのトークンの保存
`drsw` は、ローカルでビルドしたものを `ne0san-dotfiles.cachix.org` にpushするため、
初回の構築（`make`）が終わったあと、`drsw` を使う前にトークンを保存しておく。
1. cachix.orgで `ne0san-dotfiles` の書き込み権限付きトークンを発行する（発行済みのトークンがあればそれを使う）
2. `cachix authtoken <トークン>` を実行する（`~/.config/cachix/` に保存される）

### Google日本語入力の設定
手動で以下の設定を行う：
1. ConfigDialog.appを開く  
2. 「ログイン時に変換エンジンプログラムを起動する」を有効化
3. Mac再起
4. 入力ソースをGoogle日本語入力に変更
5. `aws configure`

### デフォルトブラウザを手動でArcに設定

### AppCleanerのインストール

### その他必要なアプリのインストール

### `gh`と`claude`のauth
