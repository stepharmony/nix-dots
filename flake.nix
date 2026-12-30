{
  description = "NixOS configuration for manus (desktop), spectre (laptop) and WSL";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hjem = {
      url = "github:feel-co/hjem";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    shojiwm = {
      url = "github:bea4dev/ShojiWM";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Floorp's official flake (nixpkgs dropped floorp-bin, nixpkgs#594421):
    # the upstream tarball, wrapped; their CI bumps it, so Floorp updates
    # arrive with `nix flake update`. Old in-repo package: pkgs/dormant/floorp.
    floorp = {
      url = "github:Floorp-Projects/Floorp-Nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    winpodx = {
      url = "github:kernalix7/winpodx";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # NixOS as a WSL distribution, for the wsl host (Windows side of manus).
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL/main";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # dendritic: flake-parts + auto-imported module tree. Every file under
    # ./modules is a flake-parts module; NixOS config lives in aspects under
    # flake.modules.nixos.*, composed per host in modules/hosts/. Files whose
    # path contains `/_` are plain NixOS modules excluded from the tree
    # (used by aspects, e.g. modules/desktop/niri/_*.nix).
    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:vic/import-tree";
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
