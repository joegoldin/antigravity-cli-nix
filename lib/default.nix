{ pkgs, lib }:
let
  inherit (lib)
    concatStringsSep
    foldl'
    groupBy
    mapAttrs
    mapAttrsToList
    optional
    optionalAttrs
    ;

  jsonFormat = pkgs.formats.json { };

  # ─── mkSkill ──────────────────────────────────────────────
  # $out/skills/<name>/SKILL.md (+ optional extraFiles).
  mkSkill =
    {
      name,
      description,
      allowed-tools ? [ ],
      extraFiles ? [ ],
    }:
    body:
    let
      fmFields = [
        "name: ${name}"
        "description: ${description}"
      ]
      ++ optional (allowed-tools != [ ]) "allowed-tools: ${toString allowed-tools}";
      frontmatter = "---\n" + concatStringsSep "\n" fmFields + "\n---";
      skillMd = pkgs.writeText "agy-skill-${name}-md" (frontmatter + "\n\n" + body);
      copyExtras = concatStringsSep "\n" (map (f: "cp -r ${f} $out/skills/${name}/") extraFiles);
    in
    pkgs.runCommand "agy-skill-${name}" { } ''
      mkdir -p $out/skills/${name}
      cp ${skillMd} $out/skills/${name}/SKILL.md
      ${copyExtras}
    '';

  # ─── mkAgent ──────────────────────────────────────────────
  # $out/agents/<name>.md (markdown + YAML frontmatter). `tools`/`model` are
  # optional and only emitted when set, so existing `{ name; description; }`
  # callers are unaffected. `tools` restricts the subagent's tool access
  # (Agent Manager); `model` pins its reasoning model.
  mkAgent =
    {
      name,
      description,
      tools ? [ ],
      model ? null,
    }:
    body:
    let
      fmFields = [
        "name: ${name}"
        "description: ${description}"
      ]
      ++ optional (tools != [ ]) "tools: ${concatStringsSep ", " tools}"
      ++ optional (model != null) "model: ${model}";
      frontmatter = "---\n" + concatStringsSep "\n" fmFields + "\n---";
      agentMd = pkgs.writeText "agy-agent-${name}-md" (frontmatter + "\n\n" + body);
    in
    pkgs.runCommand "agy-agent-${name}" { } ''
      mkdir -p $out/agents
      cp ${agentMd} $out/agents/${name}.md
    '';

  # ─── mkRule ───────────────────────────────────────────────
  # $out/rules/<name>.md (plain markdown).
  mkRule =
    { name }:
    body:
    let
      ruleMd = pkgs.writeText "agy-rule-${name}-md" body;
    in
    pkgs.runCommand "agy-rule-${name}" { } ''
      mkdir -p $out/rules
      cp ${ruleMd} $out/rules/${name}.md
    '';

  # ─── mkHook ───────────────────────────────────────────────
  # Pure attrset. mkPlugin collects these into per-plugin hooks.json.
  mkHook =
    {
      event,
      matcher ? "",
      name,
      command,
      timeout ? null,
      description ? null,
    }:
    {
      inherit event matcher;
      hook = {
        type = "command";
        inherit name command;
      }
      // optionalAttrs (timeout != null) { inherit timeout; }
      // optionalAttrs (description != null) { inherit description; };
    };

  # ─── mkMcpServer ──────────────────────────────────────────
  # Pure attrset. mkPlugin collects these into per-plugin mcp_config.json.
  # Caller provides `name` plus any of command/args/env/serverUrl/etc.
  mkMcpServer =
    args@{ name, ... }:
    {
      inherit name;
      config = removeAttrs args [ "name" ];
    };

  # Group hooks by event then matcher → per-plugin hooks.json schema:
  #   { <Event> = [ { matcher; hooks = [ <hookEntry> ... ]; } ... ]; }
  collectHooksByEvent =
    hooks:
    let
      byEvent = groupBy (h: h.event) hooks;
    in
    mapAttrs (
      _event: hs:
      let
        byMatcher = groupBy (h: h.matcher) hs;
      in
      mapAttrsToList (matcher: items: {
        inherit matcher;
        hooks = map (h: h.hook) items;
      }) byMatcher
    ) byEvent;

  # Build mcp_config.json content from mcpServers list.
  collectMcpServers = servers: {
    mcpServers = foldl' (acc: s: acc // { ${s.name} = s.config; }) { } servers;
  };

  # ─── mkPlugin ─────────────────────────────────────────────
  # Bundles skills/agents/rules + hooks.json + mcp_config.json + plugin.json
  # into one buildEnv with passthru.meta = { name; description; }.
  mkPlugin =
    {
      name,
      description ? "",
      skills ? [ ],
      agents ? [ ],
      rules ? [ ],
      hooks ? [ ],
      mcpServers ? [ ],
    }:
    let
      pluginJsonFile = jsonFormat.generate "plugin.json" {
        inherit name description;
      };

      pluginJsonDrv = pkgs.runCommand "agy-plugin-json-${name}" { } ''
        mkdir -p $out
        cp ${pluginJsonFile} $out/plugin.json
      '';

      hooksJsonDrv = optional (hooks != [ ]) (
        let
          hooksJsonFile = jsonFormat.generate "hooks.json" {
            hooks = collectHooksByEvent hooks;
          };
        in
        pkgs.runCommand "agy-plugin-hooks-${name}" { } ''
          mkdir -p $out
          cp ${hooksJsonFile} $out/hooks.json
        ''
      );

      mcpJsonDrv = optional (mcpServers != [ ]) (
        let
          mcpJsonFile = jsonFormat.generate "mcp_config.json" (collectMcpServers mcpServers);
        in
        pkgs.runCommand "agy-plugin-mcp-${name}" { } ''
          mkdir -p $out
          cp ${mcpJsonFile} $out/mcp_config.json
        ''
      );
    in
    pkgs.buildEnv {
      name = "agy-plugin-${name}";
      paths = [ pluginJsonDrv ] ++ skills ++ agents ++ rules ++ hooksJsonDrv ++ mcpJsonDrv;
      passthru.meta = { inherit name description; };
    };

  # ─── mkAgy ────────────────────────────────────────────────
  # Optional wrapper around the agy binary for callers that want extra args
  # or env vars baked in. Not used by the home-manager module default path.
  mkAgy =
    {
      package ? null,
      extraArgs ? [ ],
      env ? { },
    }:
    if package == null then
      throw "antigravity-cli-nix mkAgy: `package` argument is required"
    else
      let
        envExports = concatStringsSep "\n" (lib.mapAttrsToList (k: v: ''export ${k}="${toString v}"'') env);
        argsStr = concatStringsSep " " extraArgs;
      in
      pkgs.writeShellScriptBin "agy" ''
        ${envExports}
        exec ${package}/bin/agy ${argsStr} "$@"
      '';
in
{
  inherit
    mkSkill
    mkAgent
    mkRule
    mkHook
    mkMcpServer
    mkPlugin
    mkAgy
    ;
}
