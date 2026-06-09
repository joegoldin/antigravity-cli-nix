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

    mcpServers = mkOption {
      type = types.attrsOf types.attrs;
      default = { };
      example = literalExpression ''
        {
          context7 = {
            command = "npx";
            args = [ "-y" "@upstash/context7-mcp" ];
          };
          developer-knowledge = {
            serverUrl = "https://developerknowledge.googleapis.com/mcp";
          };
        }
      '';
      description = ''
        Global MCP servers, written as `{ "mcpServers": { ... } }` to each
        path in `mcpConfigPaths`. Values use Antigravity's native shape: stdio
        `{ command; args?; env?; }` or remote `{ serverUrl; headers?; oauth?; }`
        (note `serverUrl`, NOT `url`/`httpUrl`; no top-level `timeout`). MCP is
        stored in a dedicated `mcp_config.json`, NOT `settings.json`. Merged via
        a jq deep-merge on activation; skipped entirely when empty.
      '';
    };

    mcpConfigPaths = mkOption {
      type = types.listOf types.str;
      default = [
        ".gemini/antigravity-cli/mcp_config.json"
        ".gemini/config/mcp_config.json"
      ];
      description = ''
        Home-relative paths that receive the generated `mcp_config.json`.
        Antigravity's global MCP path is mid-migration; both the legacy
        (`~/.gemini/antigravity-cli/`) and the new shared (`~/.gemini/config/`)
        locations load, so both are written by default. Pin to a single path
        if your installed `agy` version warrants.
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

    home.activation =
      (optionalAttrs (cfg.settings != { }) {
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
      })
      // (optionalAttrs (cfg.mcpServers != { }) {
        copyAntigravityCliMcp = lib.hm.dag.entryAfter [ "writeBoundary" ] (
          let
            generatedMcp = pkgs.writeText "antigravity-mcp-config.json" (
              builtins.toJSON { mcpServers = cfg.mcpServers; }
            );
            mergeOne = rel: ''
              mcpFile=${config.home.homeDirectory}/${rel}

              run mkdir -p "$(dirname "$mcpFile")"

              if [[ -L "$mcpFile" ]]; then
                run unlink "$mcpFile"
              fi

              if [[ -f "$mcpFile" ]]; then
                tmpFile=$(mktemp)
                run ${lib.getExe pkgs.jq} -s '.[0] * .[1]' "$mcpFile" ${generatedMcp} > "$tmpFile"
                run mv "$tmpFile" "$mcpFile"
              else
                run cp ${generatedMcp} "$mcpFile"
              fi

              run chmod 600 "$mcpFile"
            '';
          in
          lib.concatMapStrings mergeOne cfg.mcpConfigPaths
        );
      });
  };
}
