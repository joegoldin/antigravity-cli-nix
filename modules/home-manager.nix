{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.antigravity-cli-nix;
  inherit (lib)
    literalExpression
    mkEnableOption
    mkIf
    mkOption
    optionalAttrs
    types
    ;
in
{
  options.programs.antigravity-cli-nix = {
    enable = mkEnableOption "Antigravity CLI managed declaratively by antigravity-cli-nix";

    package = mkOption {
      type = types.package;
      default = pkgs.llm-agents.antigravity-cli or pkgs.antigravity-cli;
      defaultText = literalExpression "pkgs.llm-agents.antigravity-cli";
      description = "The antigravity CLI package to install.";
    };

    plugins = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = ''
        List of plugin derivations produced by `agyLib.mkPlugin`. Each
        plugin is symlinked into
        `~/.gemini/antigravity-cli/plugins/<plugin-name>/`. The plugin's
        `passthru.meta.name` determines the install directory.
      '';
    };

    settings = mkOption {
      type = types.attrs;
      default = { };
      description = ''
        Contents of `~/.gemini/antigravity-cli/settings.json`. Written via
        a jq deep-merge activation script that preserves user-managed
        keys. Skipped entirely when empty.
      '';
    };

    extraPackages = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Extra packages installed alongside antigravity-cli.";
    };
  };

  config = mkIf cfg.enable {
    assertions = map (p: {
      assertion = (p.passthru.meta.name or null) != null;
      message =
        "antigravity-cli-nix: plugin is missing `passthru.meta.name` "
        + "(produced by `agyLib.mkPlugin`). Got: ${toString p}";
    }) cfg.plugins;

    home.packages = [ cfg.package ] ++ cfg.extraPackages;

    home.file = builtins.listToAttrs (
      map (p: {
        name = ".gemini/antigravity-cli/plugins/${p.passthru.meta.name}";
        value.source = p;
      }) cfg.plugins
    );

    home.activation = optionalAttrs (cfg.settings != { }) {
      copyAntigravityCliConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        configFile=${config.home.homeDirectory}/.gemini/antigravity-cli/settings.json
        generatedConfig=${pkgs.writeText "antigravity-cli-settings.json" (builtins.toJSON cfg.settings)}

        run mkdir -p ${config.home.homeDirectory}/.gemini/antigravity-cli

        if [[ -L "$configFile" ]]; then
          run unlink "$configFile"
        fi

        if [[ -f "$configFile" ]]; then
          tmpFile=$(mktemp)
          run ${lib.getExe pkgs.jq} -s '.[0] * .[1]' "$configFile" "$generatedConfig" > "$tmpFile"
          run mv "$tmpFile" "$configFile"
        else
          run cp "$generatedConfig" "$configFile"
        fi

        run chmod 600 "$configFile"
      '';
    };
  };
}
