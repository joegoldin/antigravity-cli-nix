# antigravity-cli-nix

Declarative [Antigravity CLI](https://antigravity.google/docs/cli-overview)
plugins, skills, agents, rules, hooks, and MCP servers for Nix.

Successor to [gemini-nix](https://github.com/joegoldin/gemini-nix), which is
archived (it targeted the deprecated `gemini-cli`).

## Usage

Add as a flake input:

```nix
inputs.antigravity-cli-nix = {
  url = "github:joegoldin/antigravity-cli-nix";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

Then in a home-manager module:

```nix
{ pkgs, lib, inputs, ... }:
let
  agyLib = import "${inputs.antigravity-cli-nix}/lib" {
    inherit pkgs;
    inherit (pkgs) lib;
  };

  mySkill = agyLib.mkSkill {
    name = "my-skill";
    description = "When to use this skill";
  } "Skill body content here.";

  myPlugin = agyLib.mkPlugin {
    name = "my-plugin";
    skills = [ mySkill ];
  };
in
{
  imports = [ "${inputs.antigravity-cli-nix}/modules/home-manager.nix" ];

  programs.antigravity-cli-nix = {
    enable = true;
    plugins = [ myPlugin ];
    settings = { };
  };
}
```

## Library — `agyLib`

| Function | Returns | Notes |
|---|---|---|
| `mkSkill { name; description; allowed-tools? []; extraFiles? []; } body` | derivation | `$out/skills/<name>/SKILL.md` |
| `mkAgent { name; description; } body` | derivation | `$out/agents/<name>.md` |
| `mkRule { name; } body` | derivation | `$out/rules/<name>.md` |
| `mkHook { event; matcher? ""; name; command; timeout?; description?; }` | attrset | Collected into per-plugin `hooks.json` |
| `mkMcpServer { name; ...; }` | attrset | Collected into per-plugin `mcp_config.json` |
| `mkPlugin { name; description?; skills?; agents?; rules?; hooks?; mcpServers?; }` | derivation | `pkgs.buildEnv` with `plugin.json` + per-plugin `hooks.json` + `mcp_config.json` |
| `mkAgy { package; extraArgs? []; env? {}; }` | `writeShellScriptBin` | Optional `agy` wrapper |

## Home-manager module

```nix
programs.antigravity-cli-nix = {
  enable        = true;                              # install antigravity + manage config
  package       = pkgs.llm-agents.antigravity;       # default
  plugins       = [ ... ];                           # list of mkPlugin derivations
  settings      = { ... };                           # ~/.gemini/antigravity-cli/settings.json
  extraPackages = [ ... ];                           # extra packages installed alongside
};
```

Each plugin's `passthru.meta.name` determines its install path under
`~/.gemini/antigravity-cli/plugins/<name>/`. Settings are merged into the
existing `settings.json` via `jq -s '.[0] * .[1]'` (user-managed keys
preserved).

## License

MIT.
