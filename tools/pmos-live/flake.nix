{
  description = "Build a RAM live-boot postmarketOS image for Nothing Phone (1) (spacewar)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f system);
    in
    {
      devShells = forAllSystems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShell {
            packages = with pkgs; [
              android-tools
              bash
              coreutils
              cpio
              curl
              findutils
              gnutar
              gzip
              python3
              squashfsTools
              zstd
            ] ++ pkgs.lib.optionals (system == "x86_64-linux") [
              pkgs.pkgsStatic.qemu-user
            ];

            shellHook = ''
              echo "spacewar postmarketOS RAM live-boot shell ready."
              echo "Run: sudo -E ./build-pmos-live.sh"
              if [ "$(uname -m)" = "x86_64" ] && ! ls /proc/sys/fs/binfmt_misc/*aarch64* >/dev/null 2>&1; then
                echo "NOTE: aarch64 binfmt_misc not detected. On NixOS, enable:"
                echo "  boot.binfmt.emulatedSystems = [ \"aarch64-linux\" ];"
              fi
            '';
          };
        });
    };
}
