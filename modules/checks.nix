# Tests run by `nix flake check`.
{ inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
    in
    {
      checks.calendar-events = pkgs.runCommand "calendar-events-test" { } ''
        export TZDIR=${pkgs.tzdata}/share/zoneinfo
        ${pkgs.python3}/bin/python3 ${./desktop/session/_calendar-events-test.py} ${./desktop/session/_calendar-events.py}
        touch $out
      '';
    };
}
