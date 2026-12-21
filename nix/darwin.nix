{
  pkgs,
  lib,
  username,
  ...
}: {
  nixpkgs.config.allowUnfreePredicate = pkg:
    builtins.elem (lib.getName pkg) [
      "1password-cli"
      "claude-code"
    ];
  # Nix設定
  nix.settings.experimental-features = "nix-command flakes";
  nix.settings.trusted-users = ["root" "@admin" "@wheel"];
  # バイナリキャッシュ(cachix)
  # substituters/trusted-public-keysを直接指定するとcache.nixos.orgのデフォルト値が
  # 上書きされて消えるため、extra-*で追加する
  nix.settings.extra-substituters = [
    "https://ne0san-dotfiles.cachix.org"
    "https://nix-community.cachix.org"
  ];
  nix.settings.extra-trusted-public-keys = [
    "ne0san-dotfiles.cachix.org-1:lxVYHCRNV+DBqzE0FfWd8d2XFQwyDtifmFmuKw6megE="
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
  ];

  system.primaryUser = username;

  users.users.${username} = {
    name = username;
    home = "/Users/${username}";
  };
  # システムパッケージ
  environment.systemPackages = with pkgs; [
    vim
  ];
  homebrew = {
    enable = true;

    # darwin-rebuild時に、nixで管理してないbrewパッケージを消すかどうか
    # "none" = 消さない（一時的なやつ残る）
    # "uninstall" = 消す
    onActivation.cleanup = "none";

    taps = [
    ];
    brews = [
    ];

    casks = [
      "1password"
      "font-0xproto-nerd-font"
      "font-daddy-time-mono-nerd-font"
      "font-hack-nerd-font"
      "font-myrica"
      "ghostty"
      "raycast"
      "thebrowsercompany-dia"
      "google-japanese-ime"
      "gcenx/wine/wine-crossover"
      "claude-duet"
    ];
  };
  # macOS システムデフォルト設定
  system.defaults = {
    # Dock
    dock = {
      autohide = true;
      show-recents = false;
      minimize-to-application = true;
      mineffect = "scale";
    };

    # Finder
    finder = {
      AppleShowAllFiles = true;
      AppleShowAllExtensions = true;
      FXPreferredViewStyle = "clmv";
      NewWindowTarget = "Home";
    };

    # スクリーンキャプチャ
    screencapture.location = "~/Pictures";

    # トラックパッド
    trackpad = {
      Clicking = true;
      TrackpadRightClick = true;
    };

    # グローバル設定
    NSGlobalDomain = {
      AppleShowAllExtensions = true;
      AppleInterfaceStyle = "Dark";
      InitialKeyRepeat = 30;
      KeyRepeat = 2;
      "com.apple.keyboard.fnState" = true;
      "com.apple.trackpad.scaling" = 1.5;
      "com.apple.swipescrolldirection" = true;
    };
    # nix-darwinに定義されてないやつはここに書く
    CustomUserPreferences = {
      NSGlobalDomain = {
        "com.apple.mouse.scaling" = 1.0;
        "com.apple.scrollwheel.scaling" = 0.4412;
      };
      "com.apple.PowerChime" = {
        ChimeOnAllHardware = false;
      };
    };
  };

  # キーボード設定
  system.keyboard = {
    enableKeyMapping = true;
    # remapCapsLockToControl = true; # CapsLockをControlに変更
  };

  # 起動音をオフ
  system.startup.chime = false;
  # システムバージョン
  system.stateVersion = 5;
}
