{
  description = "untitled-gangster-game: development environment";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = {nixpkgs, ...}: let
    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};

    checkTools = with pkgs; [
      actionlint
      alejandra
      gdscript-formatter
      godot_4_7
      just
    ];

    # Read by the export recipes in the justfile.
    exportEnv.GODOT_EXPORT_TEMPLATES = "${pkgs.godot_4_7-export-templates-bin}/share/godot/export_templates";

    mkShell = packages: env: pkgs.mkShellNoCC {inherit packages env;};
  in {
    devShells.${system} = {
      # Everything, for local work.
      default = mkShell (checkTools ++ [pkgs.blender]) exportEnv;
      # Smaller shells, so CI does not download Blender or unused templates.
      check = mkShell checkTools {};
      export = mkShell checkTools exportEnv;
    };

    formatter.${system} = pkgs.alejandra;
  };
}
