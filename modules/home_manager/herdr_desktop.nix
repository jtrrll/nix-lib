{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.herdr-desktop;

  jsonFormat = pkgs.formats.json { };

  hexColor = lib.types.strMatching "#[0-9a-fA-F]{6}";

  isFileName = name: lib.match "[A-Za-z0-9][A-Za-z0-9_.-]*" name != null;

  isKeySection =
    section:
    lib.elem section [
      "global"
      "terminal"
    ]
    || lib.match "(layout|mod):.+" section != null;

  themeType = lib.types.submodule {
    options = {
      background = lib.mkOption {
        type = hexColor;
        description = "Terminal background color.";
      };
      foreground = lib.mkOption {
        type = hexColor;
        description = "Terminal foreground color.";
      };
      selection = lib.mkOption {
        type = hexColor;
        description = "Selection background color.";
      };
      cursor = lib.mkOption {
        type = lib.types.nullOr hexColor;
        default = null;
        description = "Cursor color. Herdr derives one when unset.";
      };
      ansi = lib.mkOption {
        type = lib.types.addCheck (lib.types.listOf hexColor) (colors: lib.length colors == 16);
        description = "The 16 ANSI colors, normal then bright.";
      };
      colors = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        example = {
          accent = "#569cd6";
        };
        description = "Overrides for panel colors, which Herdr otherwise derives from the terminal colors.";
      };
    };
  };

  themeJson = theme: lib.filterAttrs (_: value: value != null && value != { }) theme;

  settingsJson = lib.filterAttrs (_: value: value != null) cfg.settings;

  namedFiles =
    directory: lib.mapAttrs' (name: value: lib.nameValuePair "herdr-app/${directory}/${name}" value);

  managedFiles = lib.mkMerge [
    {
      "herdr-app/settings.json".source = jsonFormat.generate "herdr-desktop-settings.json" settingsJson;
    }
    (namedFiles "themes" (
      lib.mapAttrs' (
        name: theme:
        lib.nameValuePair "${name}.json" {
          source = jsonFormat.generate "herdr-desktop-theme-${name}.json" (themeJson theme);
        }
      ) cfg.themes
    ))
    (namedFiles "layouts" (
      lib.mapAttrs' (
        name: layout:
        lib.nameValuePair "${name}.json" {
          source = jsonFormat.generate "herdr-desktop-layout-${name}.json" layout;
        }
      ) cfg.layouts
    ))
    (namedFiles "mods" (lib.mapAttrs (_: source: { inherit source; }) cfg.mods))
    (lib.mkIf (cfg.keys != null) {
      "herdr-app/keys.json".source = jsonFormat.generate "herdr-desktop-keys.json" cfg.keys;
    })
    (lib.mkIf (cfg.programs != null) {
      "herdr-app/programs.json".source = jsonFormat.generate "herdr-desktop-programs.json" cfg.programs;
    })
  ];

  managedPaths =
    lib.pipe
      (
        [
          "settings.json"
        ]
        ++ map (name: "themes/${name}.json") (lib.attrNames cfg.themes)
        ++ map (name: "layouts/${name}.json") (lib.attrNames cfg.layouts)
        ++ map (name: "mods/${name}/") (lib.attrNames cfg.mods)
        ++ lib.optional (cfg.keys != null) "keys.json"
        ++ lib.optional (cfg.programs != null) "programs.json"
      )
      [
        (map (path: "- `${path}`"))
        (lib.concatStringsSep "\n")
      ];

  managedNotice = ''
    # Managed by Nix

    This setup is managed by Nix and home-manager (`programs.herdr-desktop`).
    These files are read-only links into the Nix store:

    ${managedPaths}
    - `AGENTS.local.md` (this file)

    Editing them fails, and changes made in the app that would write them
    (Settings, the zoom keys) apply only until Herdr restarts. To change
    them, edit the home-manager configuration and switch. New files with
    names of their own (themes, layouts, mods, `layout.clone`, `mod.clone`)
    can be written here, but are not managed by Nix.
  '';
in
{
  options.programs.herdr-desktop = {
    enable = lib.mkEnableOption "Herdr Desktop, a desktop app for persistent terminals and coding agents";

    package = lib.mkPackageOption pkgs "herdr-desktop" { };

    corePackage = lib.mkPackageOption pkgs "herdr-core" {
      nullable = true;
      extraDescription = ''
        Puts `hc` on PATH. Herdr Desktop finds its own herdr-core without it.
        Set to `null` to leave it off PATH.
      '';
    };

    settings = lib.mkOption {
      default = { };
      example = lib.literalExpression ''
        {
          font = "Hack Nerd Font Mono";
          font_size = 14;
          option_as_alt = "on";
          theme = "vscode";
        }
      '';
      description = ''
        Contents of `settings.json`. Herdr's Settings window and zoom keys
        write this file, so their changes are lost when Herdr restarts.
      '';
      type = lib.types.submodule {
        freeformType = jsonFormat.type;
        options = {
          telemetry = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Whether Herdr sends anonymous daily usage counts.";
          };
          font = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Terminal font, used where the layout sets none.";
          };
          font_size = lib.mkOption {
            type = lib.types.nullOr lib.types.number;
            default = null;
            description = "Terminal font size, used where the layout sets none.";
          };
          theme = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.either lib.types.str (
                lib.types.submodule {
                  options = {
                    light = lib.mkOption {
                      type = lib.types.str;
                      description = "Theme shown in light appearance.";
                    };
                    dark = lib.mkOption {
                      type = lib.types.str;
                      description = "Theme shown in dark appearance.";
                    };
                  };
                }
              )
            );
            default = null;
            description = "A shipped theme or one from `themes`, or one per appearance. Used where the layout sets none.";
          };
          option_as_alt = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.enum [
                "auto"
                "on"
                "off"
                "left"
                "right"
              ]
            );
            default = null;
            description = "macOS only: whether Option sends Alt.";
          };
        };
      };
    };

    keys = lib.mkOption {
      type = lib.types.nullOr (lib.types.attrsOf (lib.types.attrsOf jsonFormat.type));
      default = null;
      example = lib.literalExpression ''
        {
          global = {
            "cmd-t" = "tab.new";
            "cmd-d" = "pane.split:right";
          };
          terminal."ctrl-left" = "send:\u001bb";
        }
      '';
      description = ''
        Contents of `keys.json`, by section (`global`, `terminal`,
        `layout:<name>`, `mod:<name>`). The file replaces Herdr's defaults
        entirely; `null` leaves it to Herdr.
      '';
    };

    themes = lib.mkOption {
      type = lib.types.attrsOf themeType;
      default = { };
      description = "Themes written to `themes/<name>.json`.";
    };

    layouts = lib.mkOption {
      type = lib.types.attrsOf jsonFormat.type;
      default = { };
      example = lib.literalExpression ''
        {
          mine = lib.recursiveUpdate (lib.importJSON ./main.json) {
            terminal_padding = [ 8 8 ];
          };
        }
      '';
      description = ''
        Layouts written to `layouts/<name>.json`. Give every node an `id`:
        Herdr writes generated ids back into the file, which fails on a
        read-only file. Herdr remembers the shown layout itself; pick it once
        with `layout.switch`.
      '';
    };

    mods = lib.mkOption {
      type = lib.types.attrsOf lib.types.path;
      default = { };
      description = "Mod folders linked to `mods/<name>`.";
    };

    programs = lib.mkOption {
      type = lib.types.nullOr jsonFormat.type;
      default = null;
      description = "Contents of `programs.json`: how programs show (name, icon, tile).";
    };

    agentsInstructions = lib.mkOption {
      type = lib.types.lines;
      default = "";
      description = ''
        Contents of `AGENTS.local.md`: notes on this setup for agents editing
        Herdr's config. Comes after a notice listing the files managed by Nix.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions =
      lib.mapAttrsToList (section: _: {
        assertion = isKeySection section;
        message = "programs.herdr-desktop.keys.${section}: the section must be `global`, `terminal`, `layout:<name>` or `mod:<name>`.";
      }) (lib.optionalAttrs (cfg.keys != null) cfg.keys)
      ++
        map
          (kind: {
            assertion = lib.all isFileName (lib.attrNames cfg.${kind});
            message = "programs.herdr-desktop.${kind}: names must be plain file names (letters, digits, `_`, `.` and `-`).";
          })
          [
            "layouts"
            "mods"
            "themes"
          ];

    warnings = lib.optional (config.xdg.configHome != "${config.home.homeDirectory}/.config") ''
      programs.herdr-desktop: xdg.configHome is not ~/.config. Herdr reads $XDG_CONFIG_HOME/herdr-app,
      but apps started outside a shell (Finder, a desktop launcher) may not see that variable and use
      ~/.config/herdr-app instead.
    '';

    home.packages = [ cfg.package ] ++ lib.optional (cfg.corePackage != null) cfg.corePackage;

    xdg.configFile = lib.mkMerge [
      managedFiles
      {
        "herdr-app/AGENTS.local.md".text = lib.concatStringsSep "\n" (
          [ managedNotice ] ++ lib.optional (cfg.agentsInstructions != "") cfg.agentsInstructions
        );
      }
    ];
  };
}
