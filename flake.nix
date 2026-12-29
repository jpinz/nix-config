{
  description = "My NixOS configuration";

  nixConfig = {
    extra-experimental-features = "nix-command flakes";
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    hardware.url = "github:NixOS/nixos-hardware";

    # Dedicated, more recent nixpkgs pin used solely to provide the Stump
    # package and NixOS module, which aren't yet present in the main `nixpkgs`.
    # Tracks `master` because Stump hasn't reached the `nixos-unstable` channel
    # branch yet.
    nixpkgs-stump.url = "github:NixOS/nixpkgs";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-colors.url = "github:misterio77/nix-colors";

    vscode-server = {
      url = "github:nix-community/nixos-vscode-server";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # MCP servers packaged for Nix
    mcp-servers-nix = {
      url = "github:natsukium/mcp-servers-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    micasa = {
      url = "github:cpcloud/micasa";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    copyparty = {
      url = "github:9001/copyparty";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Doplarr — Discord bot for requesting media through *arr backends
    doplarr = {
      url = "github:activexray/doplarr_rs";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Aurora NixOS for Apple Silicon. Don't override its nixpkgs so the kernel,
    # Mesa and firmware come from Aurora's binary cache.
    aurora.url = "github:aurora-silicon/nixos-aurora/channel-testing";

    hermes-agent.url = "github:NousResearch/hermes-agent";
    teslamate.url = "github:teslamate-org/teslamate/main";
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      deploy-rs,
      ...
    }@inputs:
    let
      inherit (self) outputs;
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;

      # Helper functions
      mkSystem =
        hostname: system: modules:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit inputs outputs;
          };
          modules = modules ++ [ ./hosts/${hostname} ];
        };

      mkHome =
        username: hostname: system: extraModules:
        home-manager.lib.homeManagerConfiguration {
          pkgs = nixpkgs.legacyPackages.${system};
          extraSpecialArgs = {
            inherit inputs outputs;
          };
          modules = [ ./home/${username}/${hostname}.nix ] ++ extraModules;
        };
    in
    {
      nixosModules = import ./modules/nixos;
      homeManagerModules = import ./modules/home-manager;
      overlays = import ./overlays;

      packages = forAllSystems (system: import ./pkgs { pkgs = nixpkgs.legacyPackages.${system}; });
      devShells = forAllSystems (system: {
        default = nixpkgs.legacyPackages.${system}.callPackage ./shell.nix { };
      });

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt);

      nixosConfigurations = {
        calculon = mkSystem "calculon" "x86_64-linux" [
          inputs.sops-nix.nixosModules.sops
          inputs.copyparty.nixosModules.default
          {
            nixpkgs.overlays = [ inputs.copyparty.overlays.default ];
          }
        ];
        hermes = mkSystem "hermes" "x86_64-linux" [ inputs.hermes-agent.nixosModules.default ];
        julian-desktop = mkSystem "julian-desktop" "x86_64-linux" [ ];

        # Uses Aurora's pinned nixpkgs and module set, mirroring the installer-generated flake.
        aurora =
          let
            inherit (inputs) aurora;
          in
          aurora.inputs.nixpkgs.lib.nixosSystem {
            system = "aarch64-linux";
            specialArgs = {
              inherit inputs outputs;
            };
            modules = [
              aurora.inputs.apple-silicon.nixosModules.default
              aurora.nixosModules.default
              aurora.nixosModules.image
              aurora.nixosModules.installed
              {
                nixpkgs.overlays = [
                  aurora.inputs.apple-silicon.overlays.default
                  aurora.overlays.default
                ];
                nix.registry.nixpkgs.flake = aurora.inputs.nixpkgs.lib.mkDefault aurora.inputs.nixpkgs;
              }
              ./hosts/aurora
            ];
          };
      };

      homeConfigurations = {
        "julian@aurora" = mkHome "julian" "aurora" "aarch64-linux" [ ];
        "julian@calculon" = mkHome "julian" "calculon" "x86_64-linux" [ ];
        "julian@generic" = mkHome "julian" "generic" "x86_64-linux" [ ];
        "julian@hermes" = mkHome "julian" "hermes" "x86_64-linux" [ ];
        "julian@jpinzer-desktop" = mkHome "julian" "wsl" "x86_64-linux" [ ];
        "julian@jpinzer-surface" = mkHome "julian" "wsl" "x86_64-linux" [ ];
      };

      deploy = {
        fastConnection = true;
        magicRollback = false;
        sshOpts = [ "-t" ];
        nodes = {
        };
      };

      # Add basic checks
      checks = builtins.mapAttrs (system: deployLib: deployLib.deployChecks self.deploy) deploy-rs.lib;
    };
}
