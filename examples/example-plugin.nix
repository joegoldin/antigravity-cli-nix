{ pkgs, lib }:
let
  l = import ../lib { inherit pkgs lib; };
in
l.mkPlugin {
  name = "example";
  description = "Smoke-test plugin for antigravity-cli-nix flake checks.";

  skills = [
    (l.mkSkill {
      name = "demo-skill";
      description = "Demo skill that does nothing.";
    } "Demo skill body.")
  ];

  agents = [
    (l.mkAgent {
      name = "demo-agent";
      description = "Demo agent that does nothing.";
    } "Demo agent body.")
  ];

  rules = [
    (l.mkRule { name = "demo-rule"; } "Demo rule body.")
  ];

  hooks = [
    (l.mkHook {
      event = "SessionStart";
      name = "demo";
      command = "/bin/true";
    })
  ];

  mcpServers = [
    (l.mkMcpServer {
      name = "demo";
      command = "/bin/true";
      args = [ ];
    })
  ];
}
