{
  description = "Declarative Antigravity CLI plugins, skills, agents, rules, hooks, and MCP for nix";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          f {
            pkgs = import nixpkgs { inherit system; };
            lib = nixpkgs.lib;
            inherit system;
          }
        );
    in
    {
      lib = forAllSystems ({ pkgs, lib, ... }: import ./lib { inherit pkgs lib; });

      homeManagerModules.default = import ./modules/home-manager.nix;
      homeManagerModules.antigravity-cli-nix = import ./modules/home-manager.nix;

      packages = forAllSystems (
        { pkgs, lib, ... }:
        {
          example-plugin = import ./examples/example-plugin.nix { inherit pkgs lib; };
        }
      );

      checks = forAllSystems (
        { pkgs, lib, ... }:
        let
          l = import ./lib { inherit pkgs lib; };
        in
        {
          eval-skill = l.mkSkill {
            name = "smoke-skill";
            description = "smoke";
          } "smoke body";

          eval-agent = l.mkAgent {
            name = "smoke-agent";
            description = "smoke";
          } "smoke body";

          eval-rule = l.mkRule { name = "smoke-rule"; } "smoke body";

          eval-plugin = import ./examples/example-plugin.nix { inherit pkgs lib; };
        }
      );
    };
}
