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
              cacert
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
              # Survive sudo -E (which strips PATH and SSL_CERT_FILE via secure_path/env_reset)
              export PMOS_NIX_PATH="$PATH"
              export PMOS_CA_BUNDLE="${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
              ${pkgs.lib.optionalString (system == "x86_64-linux") ''
              export PMOS_QEMU_AARCH64="${pkgs.pkgsStatic.qemu-user}/bin/qemu-aarch64"
              ''}
              echo "spacewar postmarketOS RAM live-boot shell ready."
              echo "Run: sudo -E ./build-pmos-live.sh"
            '';
          };
        });
    };
}
