{
  config,
  pkgs,
  lib,
  username,
  darwinManagesHomeManager ? true,
  inputs,
  ...
}: let
  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
  homeDirectory =
    if isDarwin
    then "/Users/${username}"
    else "/home/${username}";
  tle = pkgs.buildGoModule {
    pname = "tle";
    version = "1.2.0";
    src = pkgs.fetchFromGitHub {
      owner = "drand";
      repo = "tlock";
      rev = "v1.2.0";
      sha256 = "sha256-3qO5xGcKj7m033B/lWoeewUf9XbiY+GrQFBBuymOXzo=";
    };
    vendorHash = "sha256-gy2aPcOrhN1M27qYiqRvNjy987Oh7/MHMvbRLEpV3Iw=";
    subPackages = ["cmd/tle"];
  };
  # Claude Code用スキル: AIが生成した日本語を読みやすく推敲する（/yomiyasu で呼び出す）
  yomiyasu = pkgs.fetchFromGitHub {
    owner = "nanaism";
    repo = "yomiyasu";
    rev = "3979c750b5e1fe9892bd47bb354f0fb51d534ff2"; # v3.4.1
    hash = "sha256-fFMFGMrXDIhUTHnzn/wFU3rRw2mFw2diGf2lT9iXxiw=";
  };
  notify = msg:
    if pkgs.stdenv.hostPlatform.isDarwin
    then "${pkgs.terminal-notifier}/bin/terminal-notifier -title 'Claude Code' -message '${msg}'"
    else "${lib.getExe' pkgs.libnotify "notify-send"} 'Claude Code' '${msg}'";
  # darwinManagesHomeManagerは、直近にどちらのflake出力で反映したか
  # (darwinConfigurations = true / homeConfigurations = false)を表す。
  # 使わない方のエイリアス(drsw/hmsw)はshellAbbrs/shellAliasesに含めず、
  # コマンド自体が存在しない状態にする
  # drswはcachix watch-execで包み、実行中にローカルでビルドされたstore path
  # (=キャッシュにヒットしなかったもの)をne0san-dotfiles.cachix.orgへpushする
  # (事前に cachix authtoken <token> でトークンの保存が必要)
  drswAliasAttrs = lib.optionalAttrs darwinManagesHomeManager {
    drsw = "cachix watch-exec ne0san-dotfiles -- sudo USER=$USER darwin-rebuild switch --flake ~/dotfiles#ne0san --impure";
  };
  hmswAliasAttrs = lib.optionalAttrs (!darwinManagesHomeManager) {
    hmsw = "home-manager switch --flake ~/dotfiles#ne0san --impure -b backup";
  };
in {
  home.enableNixpkgsReleaseCheck = false;
  home.username = username;
  home.homeDirectory = homeDirectory;
  home.stateVersion = "25.05";
  home.packages = with pkgs;
    [
      devenv
      ripgrep
      cmake
      git-secrets
      gnupg
      tree
      lua
      nil # Nix LSP
      lua-language-server
      nerd-fonts.fira-code
      nerd-fonts.symbols-only
      gopls
      _1password-cli
      gh
      tle
      fd
      awscli2
      cachix # バイナリキャッシュ(ne0san-dotfiles.cachix.org)へのpush用
      inputs.ipi.packages.${pkgs.stdenv.hostPlatform.system}.default
    ]
    # masはmacOS専用（Mac App StoreのCLI）なので、mac以外では入れない
    ++ lib.optionals isDarwin [
      mas
    ];
  programs.home-manager.enable = true;
  programs.starship = {
    enable = true;
    settings = {
      format = "$all$env_var$time$status$character";

      time = {
        disabled = false;
        format = "🕐 [$time]($style) ";
        time_format = "%T";
      };

      status = {
        disabled = false;
        format = "[$symbol$status]($style) ";
      };
      add_newline = true;

      character = {
        success_symbol = "[➜](bold green)";
        error_symbol = "[➜](bold red)";
      };

      directory = {
        truncation_length = 99;
        truncate_to_repo = true;
      };

      # ブランチ表示はcustom.vcs_branchに一本化するため無効化
      # （jjとgitが共存するリポジトリでは、両方の表示が重複してしまうため）
      git_branch = {
        disabled = true;
      };

      custom = {
        # jjリポジトリ（gitとの共存含む）では「一番近いbookmark名+そこからのchange数」
        # （例: bookmarkの真上なら"main"、1つ先なら"main+1"、bookmarkが複数ヒットする場合は"(main,main)+1"）を、
        # 純粋なgitリポジトリではgitのブランチ名を表示する
        # jjとgitが共存する場合はjjの情報を優先する
        # bookmarkより過去のchangeにいる（＝bookmarkを遡っている）場合は、
        # 「bookmark名-遡っているchange数」を優先的に表示する（遡っている数は強調表示）
        # closest_bookmark(to) / closest_bookmark_or_remote(to) / closest_bookmark_ahead(from) は
        # programs.jujutsu.settings.revset-aliases で定義済み
        vcs_branch = {
          # shellを明示しないとSTARSHIP_SHELL（fish）経由で実行されてしまい、
          # 下記の sh/POSIX 構文（if...then...fi 等）がパースエラーになるため固定する
          shell = ["sh"];
          when = "jj root --ignore-working-copy >/dev/null 2>&1 || git rev-parse --is-inside-work-tree >/dev/null 2>&1";
          command = ''
            if jj root --ignore-working-copy >/dev/null 2>&1; then
              conflict=$(jj log --no-graph -r @ -T 'if(conflict, "💥 ")' 2>/dev/null)
              ahead_bm=$(jj log --no-graph -r 'closest_bookmark_ahead(@)' -T 'bookmarks.map(|b| b.name()).join(",")' 2>/dev/null)
              if [ -n "$ahead_bm" ]; then
                # 同名でlocal/remote両方のbookmarkがある等、複数ヒットする場合は()で囲む
                case "$ahead_bm" in
                  *,*) ahead_bm="($ahead_bm)" ;;
                esac
                dist=$(jj log --no-graph -r '@..closest_bookmark_ahead(@)' -T '"."' 2>/dev/null | wc -c | tr -d ' ')
                dist=''${dist:-0}
                if [ "$dist" -gt 0 ]; then
                  # 遡っている数を強調表示するため、太字のANSIエスケープを直接出力に埋め込む
                  # （unsafe_no_escape=trueでこの出力をそのまま解釈させる）
                  printf '%s%s\033[0m\033[1;31m-%s\033[0m' "$conflict" "$ahead_bm" "$dist"
                else
                  printf '%s%s' "$conflict" "$ahead_bm"
                fi
              else
                bm=$(jj log --no-graph -r 'closest_bookmark_or_remote(@)' -T 'bookmarks.map(|b| b.name()).join(",")' 2>/dev/null)
                if [ -n "$bm" ]; then
                  # 同名でlocal/remote両方のbookmarkがある等、複数ヒットする場合は()で囲む
                  case "$bm" in
                    *,*) bm="($bm)" ;;
                  esac
                  dist=$(jj log --no-graph -r 'closest_bookmark_or_remote(@)..@' -T '"."' 2>/dev/null | wc -c | tr -d ' ')
                  dist=''${dist:-0}
                  if [ "$dist" -gt 0 ]; then
                    # +N部分だけ薄い色にするため、ANSIエスケープを直接出力に埋め込む
                    # （unsafe_no_escape=trueでこの出力をそのまま解釈させる）
                    printf '%s%s\033[0m\033[2m+%s\033[0m' "$conflict" "$bm" "$dist"
                  else
                    printf '%s%s' "$conflict" "$bm"
                  fi
                else
                  change_id=$(jj log --no-graph -r @ -T 'change_id.shortest(8)' 2>/dev/null)
                  printf '%s%s' "$conflict" "$change_id"
                fi
              fi
            else
              git branch --show-current 2>/dev/null
            fi
          '';
          symbol = "🔧 ";
          format = "[$symbol$output]($style) ";
          style = "bold green";
          unsafe_no_escape = true;
        };
      };

      env_var = {
        STARSHIP_SHELL = {
          variable = "STARSHIP_SHELL";
          format = "[$env_value]($style) ";
          style = "bold cyan";
        };
      };
    };
  };
  programs.ghostty = {
    enable = true;
    package =
      if isDarwin
      then null
      else pkgs.ghostty; # macOSはhomebrew版を使う
    enableFishIntegration = true;

    settings =
      {
        command = "${pkgs.fish}/bin/fish";
        font-family = [
          "0xProto Nerd Font"
          "MyricaM M"
        ];
        font-size = 11.5;
      }
      // lib.optionalAttrs isDarwin {
        macos-option-as-alt = true;
      };
  };
  programs.fish = {
    enable = true;

    plugins = [
      {
        name = "bass";
        src = pkgs.fishPlugins.bass.src;
      }
    ];
    shellInit = ''
      # Nix daemonのパスを読み込み
      if test -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish
        source /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish
      end
      # Home Managerのプロファイルパスを明示的に追加
      fish_add_path --prepend --move --path $HOME/.nix-profile/bin
      fish_add_path --prepend --move --path /etc/profiles/per-user/$USER/bin
      fish_add_path --prepend --move --path /run/current-system/sw/bin
      # Homebrew (Apple Silicon) のパスを追加
      # toggletermなどのサブシェルでもbrewコマンドが使えるようにする
      if test -d /opt/homebrew
        fish_add_path --append /opt/homebrew/bin /opt/homebrew/sbin
      end
      set -gx NODE_EXTRA_CA_CERTS $HOME/macos-ca.pem
    '';
    # インタラクティブシェル用の設定
    interactiveShellInit = ''
      set fish_greeting
    '';

    # 略語設定
    shellAbbrs =
      {
        vi = "nvim";
        view = "nvim -R";
        ll = "ls -alF";
        flupd = "nix flake update --flake ~/dotfiles";
        freload = "source ~/.config/fish/config.fish";
        dev = "~/Documents/Develop/";
      }
      // drswAliasAttrs // hmswAliasAttrs;
  };

  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;

    # oh-my-zshの宣言的設定
    oh-my-zsh = {
      enable = true;
      theme = "rkj-repos";
      plugins = [
        "git"
      ];
    };

    # ヒストリ設定
    history = {
      size = 10000;
      save = 10000;
      path = "$HOME/.zsh_history";
      ignoreDups = true;
      share = true;
      extended = true; # HIST_STAMPSの代わり（タイムスタンプ記録）
    };

    # エイリアス
    shellAliases =
      {
        vi = "nvim";
        view = "nvim -R";
        ll = "ls -alF";
        flupd = "nix flake update --flake ~/dotfiles";
        zreload = "source ~/.zshrc";
        dev = "cd ~/Documents/Develop/";
      }
      // drswAliasAttrs // hmswAliasAttrs;

    # setopt系
    autocd = true;

    # その他のinitExtra（宣言的にできない部分だけ）
    initContent = ''
      setopt correct
      setopt correct_all
    '';
  };

  programs.git = {
    enable = true;

    ignores = [
      "*~"
      ".DS_Store"
    ];

    # ユーザー名/メールはNixの評価に含めず、make git-identity で生成した
    # ローカルファイルをgitが実行時に読む。生成物にユーザー情報が入らないため、
    # CIとローカルでビルド結果のハッシュが揃い、cachixにも個人情報が上がらない
    includes = [
      {path = "~/.config/git/identity";}
    ];

    settings = {
      init = {
        defaultBranch = "main";
        templatedir = "${homeDirectory}/.git-templates/git-secrets/";
      };
      commit = {
        template = "${homeDirectory}/.stCommitMsg";
      };
    };
  };

  programs.lazygit = {
    enable = true;
    settings = {
      gui = {
        language = "ja";
      };
      os = {
        editPreset = "nvim-remote";
      };
    };
  };

  programs.jujutsu = {
    enable = true;
    # ユーザー名/メールはgitと同じ理由でNixの評価に含めず、
    # make git-identity で生成する ~/.config/jj/conf.d/identity.toml から読む
    # (jjはconfig.tomlの後にconf.d/*.tomlを読み込む)
    settings = {
      ui = {
        default-command = "log";
      };
      revset-aliases = {
        # changeもしくはその集合を示すクエリのエイリアスを作成
        "closest_bookmark(to)" = "heads(::to & bookmarks())"; # toから遡る全てのchangeのうち、bookmarkがついているものだけ、の先頭
        # closest_bookmark(to)はtugなどローカルbookmarkの操作にも使うためlocalのみのまま据え置き、
        # 表示用途（push直後でまだ`jj bookmark track`していないfoo@origin等も拾いたい場合）にはこちらを使う
        "closest_bookmark_or_remote(to)" = "heads(::to & (bookmarks() | remote_bookmarks()))"; # toから遡る全てのchangeのうち、local/remote問わずbookmarkがついているものだけ、の先頭
        "closest_bookmark_ahead(from)" = "roots(from:: & (bookmarks() | remote_bookmarks()))"; # fromから進む全てのchangeのうち、local/remote問わずbookmarkがついているものだけ、の先頭（fromがbookmarkより過去にいる＝遡っている場合に該当）
      };
      aliases = {
        tug = [
          # 一番近い過去のbookmarkを一個前のchangeに移動する
          "bookmark"
          "move"
          "--from"
          "closest_bookmark(@-)"
          "--to"
          "@-"
        ];
      };
    };
  };

  programs.jjui = {
    enable = true;
    settings = {
      revisions = {
        revset = "all()"; # デフォルトのrevsetを全revisionに変更
      };
      preview = {
        show_at_start = true; # デフォルトでpreviewペインを表示する
      };
    };
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  # programs.claude-code が置く settings.json と known_marketplaces.json は、Claude Code が
  # 実行中に自分で書き換えて普通のファイルになることがある。退避（.backup）を作らずに
  # 宣言どおりの内容で上書きし、Nix に書いたものだけが有効な状態に戻す
  home.file."${config.programs.claude-code.configDir}/settings.json".force = true;
  home.file."${config.programs.claude-code.configDir}/plugins/known_marketplaces.json".force = true;

  programs.claude-code = {
    enable = true;
    skills = {
      yomiyasu = "${yomiyasu}/skills/yomiyasu";
      # 計画（plan）を5セクション・3段・1行まとめで書かせる
      readable-plan = ./claude/skills/readable-plan;
    };
    # nix/claude/plugins をマーケットプレイス「dotfiles」として登録し、そこから mod を有効にする
    # plan-fold: 計画など見出しで区切られた Markdown を、パネルで折りたたみとチェック付きで表示する
    # （plugins オプションや home.file のリンクで置くと、Claude Code が
    #   「Path escapes plugin directory」で読み込みを拒否するため、この形にしている）
    marketplaces = {
      dotfiles = ./claude/plugins;
    };
    settings.enabledPlugins = {
      "plan-fold@dotfiles" = true;
    };
    # 全プロジェクト共通の ~/.claude/CLAUDE.md
    context = ''
      # 日本語の文章について
      - 日本語の文章（ドキュメント、コメント、PRの説明、返答など）を書いたら、yomiyasu スキルを使って推敲する
    '';
    settings.hooks = {
      Notification = [
        {
          hooks = [
            {
              type = "command";
              command = notify "確認してね！";
            }
          ];
        }
      ];
      Stop = [
        {
          hooks = [
            {
              type = "command";
              command = notify "完了したよ！";
            }
          ];
        }
      ];
    };
  };
}
